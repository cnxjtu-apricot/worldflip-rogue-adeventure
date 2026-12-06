extends Node
## The host owns monster HP. Each field still resolves its own party's physics,
## action multipliers and on-hit effects, and submits the final damage once.

var arena: Node2D
var service: Node
var current_floor := 0
var chain := 0
var chain_history: Array[Dictionary] = []
var units: Dictionary = {}
var local_hits: Dictionary = {}
var summon_serials: Dictionary = {}
var wants_running := false

func attach(field: Node2D, transport: Node) -> void:
	arena = field
	service = transport
	transport.enemy_health.connect(_health_changed)
	transport.summon_spawned.connect(_summon_announced)
	transport.chain_changed.connect(_chain_changed)
	transport.floor_released.connect(_floor_released)
	transport.boss_barrage.connect(arena.vortex_boss_pressure.receive)
	transport.closed.connect(_closed)

func begin_floor(number: int) -> void:
	current_floor = number
	units.clear()
	local_hits.clear()
	summon_serials.clear()
	wants_running = false
	clear_chain()
	if number == 1 and service.released_floor == 0: service.arrive_floor(1)

func _floor_released(number: int) -> void:
	clear_chain()
	if number == current_floor and wants_running: arena.set_running(true)

func _closed(_reason: String) -> void:
	begin_floor(0)

func unit(key: String) -> Node2D:
	var ref: WeakRef = units.get(key)
	if ref == null: return null
	var entity: Node2D = ref.get_ref()
	return entity if is_instance_valid(entity) and not entity.dead else null

func cast(hero: String) -> void:
	service.submit_cast(current_floor,hero)

func clear_chain() -> void:
	chain = 0
	chain_history.clear()
	if is_instance_valid(arena.field_hud) and arena.field_hud.chain_view != null:
		arena.field_hud.chain_view.clear()

func _chain_changed(value: int, sender_id: int, hero: String, cast_sequence: int) -> void:
	var hud = arena.field_hud.chain_view if is_instance_valid(arena.field_hud) else null
	chain = value
	if value==0:
		if hud != null: hud.finish(chain_history)
		chain_history.clear()
		return
	var cast_info := {"count":value, "sender":sender_id, "hero":hero, "seq":cast_sequence}
	if value==1: chain_history.clear()
	if chain_history.size()==service.CHAIN_MAX: chain_history.pop_front()
	chain_history.append(cast_info)
	if hud != null: hud.push(cast_info)

func register(enemy: Node2D, key: String, owner: Node2D) -> void:
	if current_floor < 1: return
	var announce := key.is_empty() and is_instance_valid(owner)
	var parent_key := str(owner.get_meta("vortex_key","")) if is_instance_valid(owner) else ""
	if announce:
		var serial := int(summon_serials.get(parent_key,0))+1
		summon_serials[parent_key] = serial
		key = "%s.s%d.%s" % [parent_key,serial,enemy.identity]
	if key.is_empty(): return
	enemy.set_meta("vortex_key",key)
	units[key] = weakref(enemy)
	if announce: service.register_summon(current_floor,key,enemy.identity,parent_key,enemy.position)
	var previous: Dictionary = service.health_for(current_floor,key)
	service.register_enemy(current_floor,key,enemy.max_hp)
	if not previous.is_empty():
		_apply_health.call_deferred(current_floor,key,previous.duplicate())
	if not service.is_host():
		for spawn in service.summons_for(current_floor):
			if spawn.owner_key == key: _summon_announced(current_floor,spawn.key,spawn.enemy_id,key,spawn.pos)

func _summon_announced(number: int, key: String, id: String, owner_key: String, point: Vector2) -> void:
	if number != current_floor or service.is_host() or units.has(key): return
	var owner := unit(owner_key)
	if owner == null: return # Replayed after a late parent's registration.
	var old: Dictionary = service.health_for(number,key)
	if not old.is_empty() and float(old.hp) <= 0.0: return
	var child: Node2D = arena.spawn_world_enemy(id,point,owner.difficulty_snapshot,true,owner,key)
	if child != null: owner.action_runner.prepare_summon(child)

func grow(enemy: Node2D, factor: float) -> void:
	if factor <= enemy.contract_growth_scale: return
	if service.is_host():
		var key := str(enemy.get_meta("vortex_key",""))
		var health: Dictionary = service.health_for(current_floor,key)
		if not health.is_empty():
			service.grow_enemy(current_floor,key,minf(health.maximum*factor/float(enemy.contract_growth_scale),arena.Vortex.STAT_LIMIT))
	enemy.contract_growth_scale = factor

func heal(enemy: Node2D, amount: float) -> void:
	if service.is_host(): service.heal_enemy(current_floor,str(enemy.get_meta("vortex_key","")),amount)

func submit_hit(enemy: Node2D, amount: float, category: String, source: Dictionary, shares: Dictionary, impact: Dictionary, weak: bool) -> void:
	var key := str(enemy.get_meta("vortex_key",""))
	var seq: int = service.submit_damage(current_floor,key,amount,category!="environment")
	if seq > 0:
		# Combat effects may contain entire live multiball/particle arrays.
		# Keep only the attribution and rendering fields used by a later receipt.
		var attribution := {}
		for name in ["owner","hero","kind","pf_type","level","environment","damage_origin","display_attack_id","_display_ledger","bomb_snapshot","summon_id","pos"]:
			if source.has(name): attribution[name] = source[name]
		local_hits[seq] = {"key":key,"amount":amount,"category":category,"source":attribution,"shares":shares.duplicate(),"impact":impact.duplicate(),"weak":weak}

func _health_changed(number: int, key: String, _hp: float, _maximum: float) -> void:
	if number != current_floor or unit(key) == null: return
	# The host can receive its own reliable acknowledgement during submit_damage,
	# before that method returns the event number. Preserve each ordered snapshot.
	_apply_health.call_deferred(number,key,service.health_for(number,key).duplicate())

func _apply_health(number: int, key: String, record: Dictionary) -> void:
	if number != current_floor or service.state != "battle" or record.is_empty(): return
	var target := unit(key)
	if target == null: return
	var before: float = target.hp
	var maximum: float = record.maximum
	var remaining := clampf(float(record.hp),0.0,maximum)
	var previous_max: float = target.max_hp
	target.max_hp = maximum
	var local_hit: Dictionary = {}
	if int(record.get("sender",0)) == service.local_id():
		var seq := int(record.get("sequence",0))
		local_hit = local_hits.get(seq,{})
		local_hits.erase(seq)
	var actual := maxf(0.0,before-remaining)
	var category := str(local_hit.get("category","direct"))
	var source: Dictionary = local_hit.get("source",{})
	var weak := bool(local_hit.get("weak",false))
	var hit_amount := float(local_hit.get("amount",actual))
	var visible_hit := int(record.get("sender",0)) > 0 and actual > 0.0
	var num_at: Vector2 = target.position-Vector2(0,target.radius+8)
	if not local_hit.is_empty():
		arena.run.probe.hit(local_hit.amount,actual,local_hit.category,local_hit.source,local_hit.shares)
		arena.run.buff_runtime.custom.absorb_confirmed_hit(actual,local_hit.category,local_hit.source,local_hit.shares)
	if remaining > 0.0:
		target.hp = remaining
		if actual > 0.0 and is_equal_approx(maximum,previous_max):
			target.hit_flash = 0.14
			target.health_display.damaged(before)
		if visible_hit:
			arena.add_damage_number(num_at,hit_amount,category,source,target.get_instance_id(),weak)
		return
	arena.remove_enemy_children(target)
	var final_blow: bool = arena.final_hit.capture(target,maxf(before,hit_amount),category,source,local_hit.get("impact",{}),weak)
	if visible_hit and not final_blow:
		arena.add_damage_number(num_at,hit_amount,category,source,target.get_instance_id(),weak)
	if target.hit(before):
		arena.finish_enemy_death(target,category,source,local_hit.get("shares",{}),before,final_blow,not local_hit.is_empty())
	for seq in local_hits.keys():
		if local_hits[seq].key == key: local_hits.erase(seq)
