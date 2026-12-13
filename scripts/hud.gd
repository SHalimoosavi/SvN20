class_name Hud
extends CanvasLayer
## Menus, on-screen information and multitouch controls.
signal play_pressed
const BUTTONS := {"fire": Vector2(-140, -170), "aim": Vector2(-130, -320), "jump": Vector2(-290, -90), "crouch": Vector2(-430, -90), "reload": Vector2(-290, -230), "switch": Vector2(-270, -380)}
var pad := Control.new()
var menu := VBoxContainer.new()
var info := Label.new()
var log_label := Label.new()
var player: Actor
var held: Dictionary = {}
var stick_id := -1
var look_id := -1
var origin := Vector2.ZERO
var stick := Vector2.ZERO
var look := Vector2.ZERO
var marker := 0.0

func _ready() -> void:
	for c: Control in [pad, info, log_label, menu]:
		add_child(c)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.draw.connect(_draw_pad)
	info.position = Vector2(30, 20)
	log_label.position = Vector2(800, 20)
	menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	menu.grow_vertical = Control.GROW_DIRECTION_BOTH

func show_menu(title: String) -> void:
	player = null
	_release()
	info.text = ""
	log_label.text = ""
	_clear(title)
	_button("Play" if title == "SVN20" else "Restart", func() -> void: play_pressed.emit())
	_button("Settings", _settings)
	_button("Quit", func() -> void: get_tree().quit())

func _settings() -> void:
	_clear("SETTINGS")
	_cycle("Difficulty", "difficulty", [0, 1, 2], ["Easy", "Normal", "Hard"])
	_cycle("Sensitivity", "sens", [0.5, 1.0, 1.5, 2.0], ["0.5", "1.0", "1.5", "2.0"])
	_cycle("Graphics", "quality", [0, 1, 2], ["Low", "Medium", "High"])
	_cycle("Button size", "size", [0.8, 1.0, 1.2], ["Small", "Medium", "Large"])
	_cycle("Button opacity", "opacity", [0.3, 0.6, 0.9], ["30%", "60%", "90%"])
	_cycle("Sound volume", "volume", [0.0, 0.4, 0.8], ["Off", "Low", "High"])
	_cycle("FPS counter", "fps", [false, true], ["Off", "On"])
	_button("Back", func() -> void: show_menu("SVN20"))

func _clear(title: String) -> void:
	for c in menu.get_children():
		menu.remove_child(c)
		c.queue_free()
	var l := Label.new()
	l.text = title
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(l)
	menu.show()

func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360, 56)
	b.pressed.connect(action, CONNECT_DEFERRED)
	menu.add_child(b)
	return b

func _cycle(label: String, key: String, values: Array, names: Array) -> void:
	var b := _button("", func() -> void: pass)
	b.text = "%s: %s" % [label, names[maxi(values.find(Settings.data[key]), 0)]]
	b.pressed.connect(func() -> void:
		Settings.data[key] = values[(values.find(Settings.data[key]) + 1) % values.size()]
		Settings.save()
		b.text = "%s: %s" % [label, names[values.find(Settings.data[key])]])

func begin(p: Actor) -> void:
	player = p
	_release()
	menu.hide()

func _release() -> void:
	held.clear()
	stick_id = -1
	look_id = -1
	stick = Vector2.ZERO

func _center(key: String) -> Vector2:
	return pad.size + BUTTONS[key] * float(Settings.data.size)

func _input(event: InputEvent) -> void:
	if player == null:
		return
	var s: float = Settings.data.size
	if event is InputEventScreenTouch:
		if event.pressed:
			for key: String in BUTTONS:
				if event.position.distance_to(_center(key)) < 65 * s:
					held[event.index] = key
					if key in ["jump", "reload", "switch"]:
						player.cmd[key] = true
					elif key == "aim":
						player.cmd.aim = not player.cmd.aim
					elif key == "crouch":
						player.cmd.crouch = not player.cmd.crouch
					else:
						look_id = event.index
					return
			if event.position.x < pad.size.x * 0.4:
				stick_id = event.index
				origin = event.position
			else:
				look_id = event.index
		else:
			held.erase(event.index)
			if event.index == stick_id:
				stick_id = -1
				stick = Vector2.ZERO
			if event.index == look_id:
				look_id = -1
	elif event is InputEventScreenDrag:
		if event.index == stick_id:
			stick = ((event.position - origin) / (90.0 * s)).limit_length(1.0)
		elif event.index == look_id:
			look += event.relative

func apply_input(p: Actor) -> void:
	var sens: float = 0.004 * Settings.data.sens * (0.5 if p.cmd.aim else 1.0)
	p.rotation.y -= look.x * sens
	p.pitch = clampf(p.pitch - look.y * sens, -1.4, 1.4)
	look = Vector2.ZERO
	p.cmd.move = stick
	p.cmd.fire = "fire" in held.values()

func hitmarker() -> void:
	marker = 0.15

func feed(text: String) -> void:
	var lines := log_label.text.split("\n", false)
	lines.append(text)
	log_label.text = "\n".join(lines.slice(-4))

func _process(delta: float) -> void:
	marker -= delta
	if player:
		player.hurt = maxf(player.hurt - delta, 0.0)
	pad.queue_redraw()
	if player:
		var game := get_parent()
		var w: Dictionary = Actor.WEAPONS[player.weapon]
		info.text = "HP %d\n%s  %s\nKills %d   Time %d" % [maxi(player.health, 0), w.name, "reloading" if player.reloading > 0 else "%d/%d" % [player.ammo[player.weapon], w.mag], player.kills, int(game.time_left)]
		if not player.alive:
			info.text += "\nRespawning..."
		if Settings.data.fps:
			info.text += "\nFPS %d" % Engine.get_frames_per_second()

func _draw_pad() -> void:
	if player == null:
		return
	var c := pad.size / 2
	var col := (Color.YELLOW if player.headshot else Color.RED) if marker > 0 else Color.WHITE
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		pad.draw_line(c + d * 7, c + d * 18, col, 2)
	if player.hurt > 0.0:
		var to := player.to_local(player.hurt_from)
		var angle := atan2(to.z, to.x)
		pad.draw_arc(c, 110, angle - 0.35, angle + 0.35, 12, Color(1, 0.1, 0.1, player.hurt), 12)
	var map := Vector2(pad.size.x / 2.0, 90)
	pad.draw_rect(Rect2(map - Vector2(78, 78), Vector2(156, 156)), Color(0, 0, 0, 0.45))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			pad.draw_rect(Rect2(map + Vector2(13 * sx - 4, 13 * sz - 3) * 3.0, Vector2(24, 18)), Color(0.75, 0.7, 0.6, 0.6))
	for other: Actor in get_parent().actors:
		if other.alive and (other == player or other.cooldown > 0.0):
			pad.draw_circle(map + Vector2(other.position.x, other.position.z) * 3.0, 4, Color.WHITE if other == player else Color.RED)
	var a: float = Settings.data.opacity
	var s: float = Settings.data.size
	var base := origin if stick_id >= 0 else Vector2(180, pad.size.y - 180)
	pad.draw_circle(base, 90 * s, Color(1, 1, 1, a * 0.3))
	pad.draw_circle(base + stick * 90 * s, 35 * s, Color(1, 1, 1, a))
	for key: String in BUTTONS:
		pad.draw_circle(_center(key), 60 * s, Color(0, 0, 0, a * 0.6))
		pad.draw_string(ThemeDB.fallback_font, _center(key) + Vector2(-50, 7), key.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 100, 18, Color(1, 1, 1, a))
