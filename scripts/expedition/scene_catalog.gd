extends RefCounted
## Example world and field IDs. A content pack can map these IDs to its own art.

const ORDER := ["meadow", "quarry", "harbor"]
const chaos := {"routes": {
	"meadow": ["orchard", "clearance"],
	"quarry": ["shelf", "pass"],
	"harbor": ["jetty", "inlet"],
}}

static func wall_polygon(_field_id: String) -> PackedVector2Array:
	# A single solid around the play area, with a drain between the two flippers.
	return PackedVector2Array([
		Vector2(-80, -80), Vector2(-80, 760), Vector2(244, 760),
		Vector2(244, 600), Vector2(114, 495), Vector2(92, 456),
		Vector2(92, 132), Vector2(135, 70), Vector2(425, 70),
		Vector2(468, 132), Vector2(468, 456), Vector2(446, 495),
		Vector2(316, 600), Vector2(316, 760), Vector2(640, 760), Vector2(640, -80),
	])
