extends RefCounted
const PartyRules = preload("res://scripts/expedition/party_rules.gd")
const HERO_ORDER := ["ember", "tide", "reed"]
const HEROES := {
	"ember":{"name":"赤砂","element":"warm","pf":"strike","cost":3},
	"tide":{"name":"青潮","element":"cool","pf":"sweep","cost":3},
	"reed":{"name":"浅草","element":"leaf","pf":"arc","cost":3},
}

static func hero_path(id: String, filename: String) -> String:
	return "hero/%s/%s" % [id, filename]
