extends Node

# Pool of AudioStreamPlayers for fire-and-forget SFX.
# Usage: SFX.play("swish")  — plays the named sound if loaded.
# Sounds are loaded from assets/audio/<name>.wav (or .ogg).

const POOL_SIZE := 8

var _pool: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}

func _ready() -> void:
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)

func play(sound_name: String, volume_db: float = 0.0) -> void:
	var stream = _get_stream(sound_name)
	if stream == null:
		return
	var player := _get_free_player()
	if player == null:
		return
	player.stream = stream
	player.volume_db = volume_db
	player.play()

func _get_stream(name: String) -> AudioStream:
	if _streams.has(name):
		return _streams[name]
	for ext in ["wav", "ogg", "mp3"]:
		var path := "res://assets/audio/%s.%s" % [name, ext]
		if ResourceLoader.exists(path):
			var s: AudioStream = load(path)
			_streams[name] = s
			return s
	# No file found — silent fail
	return null

func _get_free_player() -> AudioStreamPlayer:
	for p in _pool:
		if not p.playing:
			return p
	# All busy — steal the first one
	return _pool[0]
