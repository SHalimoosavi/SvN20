extends Node
## Persistent settings and stats (user://save.cfg).
const PATH := "user://save.cfg"
var data: Dictionary = {"sens": 1.0, "quality": 1, "volume": 0.8, "difficulty": 1, "size": 1.0, "opacity": 0.6, "fps": false, "matches": 0, "wins": 0, "kills": 0}

func _ready() -> void:
	if OS.has_feature("mobile") and OS.get_processor_count() < 8:
		data.quality = 0
	var f := ConfigFile.new()
	if f.load(PATH) == OK:
		for k: String in data:
			data[k] = f.get_value("s", k, data[k])
	apply()

func save() -> void:
	var f := ConfigFile.new()
	for k: String in data:
		f.set_value("s", k, data[k])
	f.save(PATH)
	apply()

func apply() -> void:
	Engine.max_fps = 60
	AudioServer.set_bus_volume_db(0, linear_to_db(float(data.volume)))
	get_viewport().scaling_3d_scale = [0.6, 0.8, 1.0][int(data.quality)]
