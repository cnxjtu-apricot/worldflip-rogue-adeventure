extends RefCounted

const LIMIT := 20
static var _character := RegEx.create_from_string("\\X")
static var _padding := RegEx.create_from_string("^\\p{Zs}+|\\p{Zs}+$")
static var _invalid := RegEx.create_from_string("[\\p{Cc}\\p{Zl}\\p{Zp}]|(?![\\x{200C}\\x{200D}])\\p{Cf}")
static var _visible := RegEx.create_from_string("[^\\p{Z}\\p{C}\\p{M}]")

static func trimmed(value: String) -> String:
	return _padding.sub(value,"",true)

static func length(text: String) -> int:
	# Count displayed characters, including a family emoji or a composed accent.
	return _character.search_all(text).size()

static func normalize(value: Variant) -> String:
	if not value is String: return ""
	var text := trimmed(value)
	if _invalid.search(text) != null or _visible.search(text) == null or length(text) > LIMIT: return ""
	return text

static func is_registered(value: Variant) -> bool:
	return value is String and not value.is_empty() and normalize(value) == value
