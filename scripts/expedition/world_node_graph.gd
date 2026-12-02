extends RefCounted

const LEGACY_VERSION = 5
const VERSION = 6
const FOREST = "tree_forest"
const Galaxy = preload("res://scripts/expedition/galaxy_route.gd")
const BOUNDS = Vector2i(720, 1450)
const LAST_LAYER = 8
const LANDING_Y = 1310
const BOSS_Y = 138
const ENCOUNTER_KINDS = ["battle", "battle", "battle", "event", "shop", "rest"]
const LAYER_SPECIALS = {2: "event", 3: "shop", 4: "elite", 6: "elite", 7: "rest"}
const NODE_FIELDS = ["id", "type", "layer", "stage", "next"]
const NONCOMBAT_KINDS = ["event", "shop", "rest"]
const MAX_NONCOMBAT = 3

static func supports_version(version: int) -> bool:
	return version == VERSION or version == LEGACY_VERSION

static func generate(seed_value: int, world: String=FOREST, version: int=VERSION) -> Dictionary:
	if not supports_version(version) or not Galaxy.TIERS.has(world):
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ 0x307e821a
	# Keep existing forest saves on the original route stream and node IDs.
	if world != FOREST:
		rng.seed ^= world.hash()
	var prefix := "forest" if world == FOREST else "node"
	var nodes: Array[Dictionary] = []
	var previous: Array[Dictionary] = []
	var required := {}
	var safe_route := "entry"
	for layer in LAST_LAYER + 1:
		var row := _layer(layer, rng, prefix)
		if not previous.is_empty():
			_connect(previous, row, rng)
			for node in previous:
				if node.id == safe_route:
					safe_route = node.next[rng.randi_range(0, node.next.size() - 1)]
					break
		if LAYER_SPECIALS.has(layer):
			var kind: String = LAYER_SPECIALS[layer]
			var candidates := row.filter(func(node: Dictionary) -> bool: return kind != "elite" or node.id != safe_route)
			var selected: Dictionary = candidates[rng.randi_range(0, candidates.size() - 1)]
			selected.type = kind
			if kind in NONCOMBAT_KINDS:
				required[selected.id] = true
		nodes.append_array(row)
		previous = row
	if version == VERSION:
		_limit_noncombat_paths(nodes, required)
	return {"version": version, "world": world, "seed": seed_value, "bounds": [BOUNDS.x, BOUNDS.y], "nodes": nodes}

static func _limit_noncombat_paths(nodes: Array[Dictionary], required: Dictionary) -> void:
	# Leave enough space for the guaranteed facilities further down any branch.
	var reserved := {}
	for index in range(nodes.size() - 1, -1, -1):
		var node := nodes[index]
		var count := 0
		for target in node.next:
			count = maxi(count, int(reserved[target]) + int(required.has(target)))
		reserved[node.id] = count

	# At a branch merge the longest prefix governs whether an optional stop fits.
	var prefix_counts := {"entry": 0}
	for node in nodes:
		var count := int(prefix_counts[node.id])
		if node.type in NONCOMBAT_KINDS:
			if required.has(node.id) or count + 1 + int(reserved[node.id]) <= MAX_NONCOMBAT:
				count += 1
			else:
				node.type = "battle"
		for target in node.next:
			prefix_counts[target] = maxi(count, int(prefix_counts.get(target, 0)))

static func _layer(layer: int, rng: RandomNumberGenerator, prefix: String) -> Array[Dictionary]:
	if layer == 0 or layer == LAST_LAYER:
		var endpoint := "entry" if layer == 0 else "boss"
		var y := LANDING_Y if layer == 0 else BOSS_Y
		return [{"id": endpoint, "type": endpoint, "layer": layer, "stage": 0 if layer == 0 else 3,
			"pos": [roundi(BOUNDS.x * 0.5), y], "next": []}]
	var count := rng.randi_range(2, 4)
	var center_y := roundi(lerpf(LANDING_Y, BOSS_Y, float(layer) / LAST_LAYER)) + rng.randi_range(-24, 24)
	var stage := mini(floori((layer - 1) / 2.0), 2)
	var row: Array[Dictionary] = []
	for column in count:
		var position_x := roundi(lerpf(125, BOUNDS.x - 125, float(column) / (count - 1))) + rng.randi_range(-38, 38)
		var kind := "battle" if layer == 1 else str(ENCOUNTER_KINDS[rng.randi_range(0, ENCOUNTER_KINDS.size() - 1)])
		row.append({"id": "%s_%d_%d" % [prefix, layer, column], "type": kind, "layer": layer, "stage": stage,
			"pos": [position_x, center_y], "next": []})
	return row

static func _connect(from_row: Array[Dictionary], to_row: Array[Dictionary], rng: RandomNumberGenerator) -> void:
	# Nearest neighbors along two horizontal rows preserve their order.
	# Match from both sides so each station has a predecessor and successor.
	var pairs: Array[Vector2i] = []
	for column in from_row.size():
		pairs.append(Vector2i(column, _closest_column(to_row, from_row[column].pos[0])))
	for column in to_row.size():
		var pair := Vector2i(_closest_column(from_row, to_row[column].pos[0]), column)
		if pair not in pairs:
			pairs.append(pair)
	var branches: Array[Vector2i] = []
	for from_column in from_row.size():
		for to_column in to_row.size():
			var pair := Vector2i(from_column, to_column)
			var horizontal_gap := absf(float(from_row[from_column].pos[0]) - float(to_row[to_column].pos[0]))
			if horizontal_gap <= 248.0 and pair not in pairs and not _crosses(pair, pairs):
				branches.append(pair)
	if not branches.is_empty():
		pairs.append(branches[rng.randi_range(0, branches.size() - 1)])
	for pair in pairs:
		from_row[pair.x].next.append(to_row[pair.y].id)
	for node in from_row:
		node.next.sort()

static func _closest_column(row: Array[Dictionary], position_x: float) -> int:
	var closest := 0
	var gap := INF
	for column in row.size():
		var candidate_gap := absf(float(row[column].pos[0]) - position_x)
		if candidate_gap < gap:
			gap = candidate_gap
			closest = column
	return closest

static func _crosses(candidate: Vector2i, edges: Array[Vector2i]) -> bool:
	for edge in edges:
		if (candidate.x - edge.x) * (candidate.y - edge.y) < 0:
			return true
	return false

static func valid_layout(value: Variant) -> bool:
	if not value is Dictionary or not Galaxy.TIERS.has(value.get("world")):
		return false
	var version: Variant = value.get("version")
	if version != LEGACY_VERSION and version != VERSION:
		return false
	var seed_value: Variant = value.get("seed")
	if not seed_value is int and not seed_value is float:
		return false
	if not is_finite(float(seed_value)) or seed_value < 0 or seed_value > 9007199254740991 or seed_value != floorf(float(seed_value)):
		return false
	var expected := generate(int(seed_value), value.world, int(version))
	var rows: Variant = value.get("nodes")
	if not _matches_point(value.get("bounds"), expected.bounds) or not rows is Array or rows.size() != expected.nodes.size():
		return false
	for index in rows.size():
		var row: Variant = rows[index]
		if not row is Dictionary or not _matches_point(row.get("pos"), expected.nodes[index].pos):
			return false
		for field in NODE_FIELDS:
			if row.get(field) != expected.nodes[index][field]:
				return false
	return true

static func _matches_point(value: Variant, expected: Array) -> bool:
	if not value is Array or value.size() != 2:
		return false
	for axis in 2:
		var coordinate: Variant = value[axis]
		if not coordinate is int and not coordinate is float:
			return false
		if coordinate != expected[axis]:
			return false
	return true
