extends Node

# Stats: speed, shoot, dunk, block, steal, height_mod
# height_mod: 1.0 = normal, 1.2 = tall
const ROSTER := {
	"kuroko":      { "name": "Kuroko",      "team": "SEIRIN",   "speed": 8,  "shoot": 5,  "dunk": 3,  "block": 4,  "steal": 10, "height": 0.9,  "special": "ignite_pass" },
	"kagami":      { "name": "Kagami",      "team": "SEIRIN",   "speed": 8,  "shoot": 7,  "dunk": 10, "block": 8,  "steal": 5,  "height": 1.1,  "special": "meteor_jam" },
	"aomine":      { "name": "Aomine",      "team": "TOUOU",    "speed": 10, "shoot": 9,  "dunk": 9,  "block": 6,  "steal": 8,  "height": 1.05, "special": "formless_shot" },
	"wakamatsu":   { "name": "Wakamatsu",   "team": "TOUOU",    "speed": 6,  "shoot": 5,  "dunk": 8,  "block": 7,  "steal": 4,  "height": 1.2,  "special": "power_dunk" },
	"kise":        { "name": "Kise",        "team": "KAIJO",    "speed": 9,  "shoot": 8,  "dunk": 8,  "block": 7,  "steal": 7,  "height": 1.1,  "special": "perfect_copy" },
	"kasamatsu":   { "name": "Kasamatsu",   "team": "KAIJO",    "speed": 7,  "shoot": 8,  "dunk": 4,  "block": 5,  "steal": 7,  "height": 1.0,  "special": "clutch_three" },
	"midorima":    { "name": "Midorima",    "team": "SHUTOKU",  "speed": 5,  "shoot": 10, "dunk": 3,  "block": 8,  "steal": 4,  "height": 1.2,  "special": "sky_direct_3" },
	"takao":       { "name": "Takao",       "team": "SHUTOKU",  "speed": 8,  "shoot": 7,  "dunk": 4,  "block": 4,  "steal": 8,  "height": 0.95, "special": "hawk_eye_pass" },
	"murasakibara": { "name": "Murasakibara", "team": "YOSEN",  "speed": 4,  "shoot": 6,  "dunk": 9,  "block": 10, "steal": 3,  "height": 1.3,  "special": "thors_hammer" },
	"himuro":      { "name": "Himuro",      "team": "YOSEN",    "speed": 7,  "shoot": 8,  "dunk": 5,  "block": 5,  "steal": 6,  "height": 1.0,  "special": "mirage_shot" },
	"akashi":      { "name": "Akashi",      "team": "RAKUZAN",  "speed": 9,  "shoot": 9,  "dunk": 7,  "block": 8,  "steal": 10, "height": 0.95, "special": "emperor_eye" },
	"mibuchi":     { "name": "Mibuchi",     "team": "RAKUZAN",  "speed": 7,  "shoot": 9,  "dunk": 4,  "block": 5,  "steal": 5,  "height": 1.0,  "special": "clutch_three" },
}

const TEAMS := {
	"SEIRIN":  { "color": Color(0.8, 0.1, 0.1), "players": ["kuroko", "kagami"] },
	"TOUOU":   { "color": Color(0.1, 0.2, 0.8), "players": ["aomine", "wakamatsu"] },
	"KAIJO":   { "color": Color(0.85, 0.75, 0.1), "players": ["kise", "kasamatsu"] },
	"SHUTOKU": { "color": Color(0.1, 0.6, 0.6), "players": ["midorima", "takao"] },
	"YOSEN":   { "color": Color(0.5, 0.1, 0.8), "players": ["murasakibara", "himuro"] },
	"RAKUZAN": { "color": Color(0.5, 0.05, 0.05), "players": ["akashi", "mibuchi"] },
}

func get_player(key: String) -> Dictionary:
	return ROSTER.get(key, {})

func get_team(name: String) -> Dictionary:
	return TEAMS.get(name, {})

func team_names() -> Array:
	return TEAMS.keys()
