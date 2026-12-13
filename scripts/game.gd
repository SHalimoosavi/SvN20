extends Node3D
## Match rules and arena construction. Input lives in hud.gd, simulation in actor.gd.
const KILL_LIMIT := 25
const TIME_LIMIT := 300.0
const SPAWNS: Array[Vector3] = [Vector3(-22, 0.1, -22), Vector3(22, 0.1, -22), Vector3(-22, 0.1, 22), Vector3(22, 0.1, 22), Vector3(0, 0.1, -23), Vector3(0, 0.1, 23), Vector3(-23, 0.1, 0), Vector3(23, 0.1, 0)]
var region := NavigationRegion3D.new()
var hud := Hud.new()
var actors: Array[Actor] = []
var covers: Array[Vector3] = []
var player: Actor
var camera := Camera3D.new()
var time_left := 0.0
var running := false
var world := Node3D.new()
var viewmodel := Node3D.new()
var _shown := -1
var _bob := 0.0

func _ready() -> void:
	add_child(world)
	add_child(hud)
	hud.play_pressed.connect(start)
	_build_map()
	camera.position = Vector3(0, 30, 35)
	camera.rotation.x = -0.75
	add_child(camera)
	camera.make_current()
	hud.show_menu("SVN20")
	if "--smoke" in OS.get_cmdline_user_args():
		start()

func _box(pos: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	box.material = mat
	mi.mesh = box
	body.add_child(mi)
	region.add_child(body)

func _build_map() -> void:
	add_child(region)
	_box(Vector3(0, -0.5, 0), Vector3(52, 1, 52), Color(0.35, 0.4, 0.33))
	for s: float in [-1.0, 1.0]:
		_box(Vector3(26 * s, 2, 0), Vector3(1, 4, 52), Color.DIM_GRAY)
		_box(Vector3(0, 2, 26 * s), Vector3(52, 4, 1), Color.DIM_GRAY)
		for t: float in [-1.0, 1.0]:
			_box(Vector3(13 * s, 2, 13 * t), Vector3(8, 4, 6), Color(0.6, 0.5, 0.4))
			_box(Vector3(5 * s, 0.6, 5 * t), Vector3(3, 1.2, 1), Color(0.3, 0.45, 0.6))
			covers.append(Vector3(5 * s, 0, 6.5 * t))
		_box(Vector3(14 * s, 0.6, 0), Vector3(1, 1.2, 5), Color(0.6, 0.35, 0.25))
		_box(Vector3(0, 1.5, 13 * s), Vector3(6, 3, 1), Color(0.55, 0.55, 0.5))
		covers.append(Vector3(15.5 * s, 0, 0))
		covers.append(Vector3(0, 0, 14.5 * s))
	var nav := NavigationMesh.new()
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.agent_radius = 0.5
	nav.agent_max_climb = 0.25
	region.navigation_mesh = nav
	region.bake_navigation_mesh(false)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.0, 0.6, 0)
	sun.shadow_enabled = Settings.data.quality == 2
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = sky
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.fog_enabled = true
	env.environment.fog_density = 0.002
	env.environment.fog_light_color = Color(0.7, 0.75, 0.8)
	add_child(env)

func start() -> void:
	for c in world.get_children():
		world.remove_child(c)
		c.queue_free()
	actors.clear()
	for i in 8:
		var a := Actor.new()
		a.setup("You" if i == 0 else "Bot %d" % i, Color.SKY_BLUE if i == 0 else Color.from_hsv(i / 24.0, 0.7, 0.85))
		a.position = SPAWNS[i]
		a.rotation.y = atan2(SPAWNS[i].x, SPAWNS[i].z)
		a.damage_scale = 1.0 if i == 0 else 0.4
		a.died.connect(_on_died)
		world.add_child(a)
		actors.append(a)
	player = actors[0]
	player.mesh.visible = false
	player.hit_landed.connect(hud.hitmarker)
	for i in range(1, 8):
		var brain := BotBrain.new()
		brain.bot = actors[i]
		brain.actors = actors
		brain.points = SPAWNS + covers
		brain.covers = covers
		world.add_child(brain)
	camera.reparent(player.head, false)
	camera.transform = Transform3D.IDENTITY
	for c in camera.get_children():
		camera.remove_child(c)
	for c in viewmodel.get_children():
		c.free()
	camera.add_child(viewmodel)
	_shown = -1
	camera.near = 0.05
	time_left = TIME_LIMIT
	running = true
	hud.begin(player)

func _on_died(victim: Actor, killer: Actor) -> void:
	hud.feed("%s eliminated %s" % [killer.display_name, victim.display_name])
	if killer.kills >= KILL_LIMIT:
		_finish.call_deferred()
		return
	get_tree().create_timer(3.0, false).timeout.connect(func() -> void:
		if running and is_instance_valid(victim):
			victim.respawn(_safe_spawn()))

func _safe_spawn() -> Vector3:
	var best := SPAWNS[0]
	var score := -1.0
	for s in SPAWNS:
		var near := 999.0
		for a in actors:
			if a.alive:
				near = minf(near, s.distance_to(a.position))
		if near > score:
			score = near
			best = s
	return best

func _process(delta: float) -> void:
	if not running:
		return
	if _shown != player.weapon:
		_shown = player.weapon
		for c in viewmodel.get_children():
			c.queue_free()
		viewmodel.add_child(Actor.make_gun(_shown))
		viewmodel.scale = Vector3.ONE * 0.8
		viewmodel.position.y = -0.7
		viewmodel.scale = Vector3.ONE * 0.55
	_bob += delta * Vector2(player.velocity.x, player.velocity.z).length() * 1.8
	var aiming: bool = player.cmd.aim
	var kick := maxf(player.cooldown, 0.0) * 0.25
	var rest := Vector3(0.0 if aiming else 0.2, -0.13 if aiming else -0.19, -0.55 + minf(kick, 0.08))
	rest += Vector3(cos(_bob) * 0.012, absf(sin(_bob)) * 0.012, 0)
	viewmodel.position = viewmodel.position.lerp(rest, minf(delta * 14.0, 1.0))
	viewmodel.rotation.x = lerpf(viewmodel.rotation.x, -0.7 if player.reloading > 0.0 else 0.0, minf(delta * 8.0, 1.0))
	viewmodel.visible = player.alive

func _physics_process(delta: float) -> void:
	if not running:
		return
	time_left -= delta
	hud.apply_input(player)
	camera.fov = 45.0 if player.cmd.aim else 75.0
	if time_left <= 0.0:
		_finish()

func _finish() -> void:
	if not running:
		return
	running = false
	var table := actors.duplicate()
	table.sort_custom(func(a: Actor, b: Actor) -> bool: return a.kills > b.kills)
	var text := "RESULTS\n"
	for a: Actor in table:
		text += "%s   %d / %d\n" % [a.display_name, a.kills, a.deaths]
	Settings.data.matches += 1
	Settings.data.kills += player.kills
	Settings.data.wins += 1 if table[0] == player else 0
	Settings.save()
	for c in world.get_children():
		c.process_mode = Node.PROCESS_MODE_DISABLED
	hud.show_menu(text)
