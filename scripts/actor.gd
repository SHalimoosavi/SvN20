class_name Actor
extends CharacterBody3D
## Shared simulation for players and bots. It only reads `cmd`, so a network peer can fill it later.
signal died(victim: Actor, killer: Actor)
signal hit_landed
const WEAPONS: Array[Dictionary] = [
	{"name": "Rifle", "dmg": 22, "rate": 0.11, "mag": 30, "reload": 1.8, "spread": 0.015, "pellets": 1, "kick": 0.009},
	{"name": "SMG", "dmg": 15, "rate": 0.07, "mag": 35, "reload": 1.5, "spread": 0.035, "pellets": 1, "kick": 0.006},
	{"name": "Pistol", "dmg": 30, "rate": 0.28, "mag": 12, "reload": 1.1, "spread": 0.012, "pellets": 1, "kick": 0.015},
	{"name": "Shotgun", "dmg": 14, "rate": 0.8, "mag": 6, "reload": 2.2, "spread": 0.08, "pellets": 8, "kick": 0.04},
]
var cmd: Dictionary = {"move": Vector2.ZERO, "fire": false, "reload": false, "jump": false, "crouch": false, "aim": false, "switch": false}
var display_name := "Bot"
var health := 100
var kills := 0
var deaths := 0
var weapon := 0
var ammo: Array[int] = []
var cooldown := 0.0
var reloading := 0.0
var pitch := 0.0
var alive := true
var shield := 3.0
var damage_scale := 1.0
var head := Node3D.new()
var shape := CollisionShape3D.new()
var mesh := Node3D.new()
var soldier := Soldier.new()
var gun_holder := Node3D.new()
var _shown := -1
var hurt := 0.0
var hurt_from := Vector3.ZERO
var headshot := false
var _sound := AudioStreamPlayer3D.new()
var _flash := OmniLight3D.new()

func setup(label: String, color: Color) -> void:
	display_name = label
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	add_child(mesh)
	mesh.add_child(soldier)
	soldier.shirt = color.lerp(Color(0.25, 0.32, 0.18), 0.85)
	add_child(gun_holder)
	_sound.stream = make_shot()
	_sound.max_distance = 45.0
	add_child(_sound)
	_flash.light_color = Color(1.0, 0.7, 0.3)
	_flash.position = Vector3(0.15, -0.15, -1.0)
	_flash.visible = false
	head.add_child(_flash)
	head.position.y = 1.55
	add_child(head)
	refill()

func refill() -> void:
	ammo.assign(WEAPONS.map(func(w: Dictionary) -> int: return w.mag))
	health = 100
	reloading = 0.0

func _physics_process(delta: float) -> void:
	if not alive:
		return
	cooldown -= delta
	shield -= delta
	if cmd.switch:
		cmd.switch = false
		weapon = (weapon + 1) % WEAPONS.size()
		reloading = 0.0
	var w := WEAPONS[weapon]
	if reloading > 0.0:
		reloading -= delta
		if reloading <= 0.0:
			ammo[weapon] = w.mag
	elif (cmd.reload and ammo[weapon] < w.mag) or ammo[weapon] == 0:
		reloading = w.reload
	elif cmd.fire and cooldown <= 0.0:
		_shoot(w)
	cmd.reload = false
	var crouched: bool = cmd.crouch
	(shape.shape as CapsuleShape3D).height = 1.2 if crouched else 1.8
	shape.position.y = 0.6 if crouched else 0.9
	mesh.scale.y = 0.67 if crouched else 1.0
	_flash.visible = cooldown > float(WEAPONS[weapon].rate) - 0.05
	head.position.y = 1.0 if crouched else 1.55
	head.rotation.x = pitch
	var move: Vector2 = cmd.move
	var dir := global_basis * Vector3(move.x, 0, move.y)
	var speed := 2.8 if crouched or cmd.aim else 5.5
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	elif cmd.jump:
		velocity.y = 6.5
	cmd.jump = false
	move_and_slide()

func _shoot(w: Dictionary) -> void:
	ammo[weapon] -= 1
	cooldown = w.rate
	_sound.play()
	var spread: float = w.spread * (0.4 if cmd.aim else 1.0)
	for i in int(w.pellets):
		var d := -head.global_basis.z + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))
		var from := head.global_position
		var query := PhysicsRayQueryParameters3D.create(from, from + d.normalized() * 80.0, 0xFFFFFFFF, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		var end: Vector3 = hit.position if hit else from + d.normalized() * 80.0
		_tracer(from + head.global_basis * Vector3(0.2, -0.2, -0.9), end)
		if hit and hit.collider is Actor:
			var victim := hit.collider as Actor
			var h: float = end.y - victim.position.y
			headshot = h > (0.95 if victim.cmd.crouch else 1.5)
			var zone := 2.0 if headshot else (0.75 if h < 0.8 else 1.0)
			victim.damage(ceili(w.dmg * damage_scale * zone), self)
			hit_landed.emit()
	pitch = clampf(pitch + w.kick, -1.4, 1.4)

func damage(amount: int, from: Actor) -> void:
	if not alive or shield > 0.0:
		return
	health -= amount
	hurt = 0.8
	hurt_from = from.position
	if health <= 0:
		alive = false
		gun_holder.visible = false
		soldier.die()
		shape.set_deferred("disabled", true)
		deaths += 1
		from.kills += 1
		died.emit(self, from)

func respawn(at: Vector3) -> void:
	position = at
	velocity = Vector3.ZERO
	refill()
	shield = 3.0
	alive = true
	soldier.rotation.y = 0.0
	shape.set_deferred("disabled", false)

## Kenney blaster scaled to a per-weapon length, muzzle towards -Z.
static func make_gun(index: int) -> Node3D:
	var gun := Node3D.new()
	var model: Node3D = load("res://assets/guns/blaster-%s.glb" % ["d", "j", "k", "a"][index]).instantiate()
	model.scale = Vector3.ONE * [0.9, 0.9, 0.6, 1.0][index]
	gun.add_child(model)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var mat: StandardMaterial3D = mi.mesh.surface_get_material(0).duplicate()
		mat.albedo_color = Color(0.3, 0.3, 0.32)
		mi.material_override = mat
	return gun

func _process(_delta: float) -> void:
	soldier.animate(self)
	if _shown != weapon:
		_shown = weapon
		for c in gun_holder.get_children():
			c.queue_free()
		gun_holder.add_child(make_gun(weapon))
	gun_holder.visible = alive and mesh.visible
	var hand := soldier.skeleton.find_bone("hand_r")
	gun_holder.global_position = (soldier.skeleton.global_transform * soldier.skeleton.get_bone_global_pose(hand)).origin
	gun_holder.global_basis = head.global_basis

func _tracer(from: Vector3, to: Vector3) -> void:
	if from.distance_to(to) < 1.0:
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.015, 0.015, from.distance_to(to))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.8, 0.3)
	box.material = mat
	mi.mesh = box
	get_parent().add_child(mi)
	mi.look_at_from_position((from + to) / 2.0, to)
	get_tree().create_timer(0.05, false).timeout.connect(mi.queue_free)

## Gunshot synthesised as decaying noise; no audio files are shipped.
static func make_shot() -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(3300)
	for i in bytes.size():
		bytes.encode_s8(i, int(randf_range(-110, 110) * exp(-i / 600.0)))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = 22050
	wav.data = bytes
	return wav
