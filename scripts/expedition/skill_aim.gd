extends RefCounted
## Resolve cast direction once. The same direction is used for aim preview and impact.

static func nearest_enemy(enemies: Array, origin: Vector2, limit := INF) -> Node2D:
	var result: Node2D
	var distance := limit
	for enemy in enemies:
		if not is_instance_valid(enemy) or enemy.dead:
			continue
		var next_distance: float = origin.distance_to(enemy.position)
		if next_distance < distance:
			distance = next_distance
			result = enemy
	return result

static func direction(origin: Vector2, target_position: Vector2, forward: Vector2, fixed: String) -> Vector2:
	match fixed:
		"up": return Vector2.UP
		"down": return Vector2.DOWN
		"left": return Vector2.LEFT
		"right": return Vector2.RIGHT
	if not forward.is_zero_approx():
		return forward
	var heading := origin.direction_to(target_position)
	return Vector2.UP if heading.is_zero_approx() else heading
