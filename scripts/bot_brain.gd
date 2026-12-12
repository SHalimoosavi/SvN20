class_name BotBrain
extends Node
## Produces commands for one bot: patrol, chase, take cover when hurt, shoot.
var bot: Actor
var actors: Array[Actor]
var points: Array[Vector3]
var covers: Array[Vector3]
var agent := NavigationAgent3D.new()
var think := 0.0
var seen := 0.0
var target: Actor

func _ready() -> void:
	bot.add_child(agent)

func _physics_process(delta: float) -> void:
	if not bot.alive:
		return
	var level: int = Settings.data.difficulty
	think -= delta
	if think <= 0.0:
		think = 0.3
		target = _visible_enemy()
		if target and bot.health < 40:
			agent.target_position = _nearest_cover()
		elif target:
			agent.target_position = target.position
		elif agent.is_navigation_finished():
			agent.target_position = points.pick_random()
	var next := agent.get_next_path_position()
	var to := next - bot.position
	to.y = 0
	var look := to
	bot.cmd.fire = false
	if is_instance_valid(target) and target.alive:
		seen += delta
		var aim := target.head.global_position + Vector3.DOWN * 0.4 - bot.head.global_position
		look = Vector3(aim.x, 0, aim.z)
		var err: float = [0.09, 0.05, 0.025][level]
		bot.pitch = atan2(aim.y, look.length()) + randf_range(-err, err)
		if seen > [0.9, 0.5, 0.25][level]:
			bot.cmd.fire = true
			look = look.rotated(Vector3.UP, randf_range(-err, err))
	else:
		seen = 0.0
		bot.pitch = 0.0
	if look.length() > 0.1:
		bot.rotation.y = atan2(-look.x, -look.z)
	var local := bot.basis.inverse() * to.normalized()
	bot.cmd.move = Vector2.ZERO if agent.is_navigation_finished() else Vector2(local.x, local.z)

func _visible_enemy() -> Actor:
	var best: Actor = null
	var dist := 35.0
	for a in actors:
		var d := bot.position.distance_to(a.position)
		if a == bot or not a.alive or d >= dist:
			continue
		var q := PhysicsRayQueryParameters3D.create(bot.head.global_position, a.head.global_position, 0xFFFFFFFF, [bot.get_rid()])
		var hit := bot.get_world_3d().direct_space_state.intersect_ray(q)
		if hit and hit.collider == a:
			best = a
			dist = d
	return best

func _nearest_cover() -> Vector3:
	var best := covers[0]
	for c in covers:
		if bot.position.distance_to(c) < bot.position.distance_to(best):
			best = c
	return best
