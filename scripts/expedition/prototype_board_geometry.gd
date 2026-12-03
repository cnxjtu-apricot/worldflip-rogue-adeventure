extends RefCounted
## Neutral training field, authored in board coordinates. The collision core
## mirrors the right paddle horizontally before applying its angle.
const PIVOTS := [Vector2(56,250), Vector2(170,250)]
const WALL := [Vector2(-20,-20),Vector2(-20,320),Vector2(85,320),Vector2(85,281),
	Vector2(36,248),Vector2(36,42),Vector2(188,42),Vector2(188,248),
	Vector2(142,281),Vector2(142,320),Vector2(245,320),Vector2(245,-20)]
const LEFT := [Vector2(0,-3),Vector2(47,12),Vector2(45,18),Vector2(-2,4)]
const RIGHT := LEFT
const SPRITE_OFFSETS := [Vector2(22,7),Vector2(-22,7)]
# The board reflects the right sprite on its local Y axis. The extra half turn
# mirrors the left paddle across the field while keeping the hinge at its pivot.
const SPRITE_ROTATIONS := [-1.26, 1.26 - PI]
