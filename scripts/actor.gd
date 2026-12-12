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
var legs: Array[Node3D] = []
var _walk := 0.0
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
	var skin := Color(0.75, 0.55, 0.42)
	var dark := color.darkened(0.55)
	_part(mesh, Vector3(0.52, 0.66, 0.3), Vector3(0, 1.17, 0), color)
	_part(mesh, Vector3(0.4, 0.4, 0.14), Vector3(0, 1.18, 0.22), dark)
	_part(mesh, Vector3(0.28, 0.28, 0.28), Vector3(0, 1.64, 0), skin)
	_part(mesh, Vector3(0.34, 0.14, 0.34), Vector3(0, 1.8, 0), dark)
	for side: float in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(0.14 * side, 0.85, 0)
		mesh.add_child(leg)
		legs.append(leg)
		_part(leg, Vector3(0.2, 0.85, 0.22), Vector3(0, -0.42, 0), dark)
		var arm := _part(mesh, Vector3(0.13, 0.13, 0.5), Vector3(0.28 * side, 1.3, -0.24), color)
		arm.rotation.y = 0.45 * side
	mesh.add_child(make_gun(Vector3(0.05, 1.3, -0.55)))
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
	_walk += delta * Vector2(velocity.x, velocity.z).length() * 2.2
	var swing := sin(_walk) * 0.6 if Vector2(velocity.x, velocity.z).length() > 0.5 else 0.0
	legs[0].rotation.x = swing
	legs[1].rotation.x = -swing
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
		if hit and hit.collider is Actor:
			(hit.collider as Actor).damage(ceili(w.dmg * damage_scale), self)
			hit_landed.emit()
	pitch = clampf(pitch + w.kick, -1.4, 1.4)

func damage(amount: int, from: Actor) -> void:
	if not alive or shield > 0.0:
		return
	health -= amount
	if health <= 0:
		alive = false
		visible = false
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
	visible = true
	shape.set_deferred("disabled", false)

static func _part(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	box.material = mat
	mi.mesh = box
	mi.position = at
	parent.add_child(mi)
	return mi

static func make_gun(at: Vector3) -> Node3D:
	var gun := Node3D.new()
	gun.position = at
	var metal := Color(0.12, 0.12, 0.13)
	_part(gun, Vector3(0.08, 0.11, 0.45), Vector3.ZERO, metal)
	_part(gun, Vector3(0.04, 0.04, 0.35), Vector3(0, 0.02, -0.38), metal)
	_part(gun, Vector3(0.06, 0.18, 0.09), Vector3(0, -0.13, -0.05), metal)
	_part(gun, Vector3(0.07, 0.1, 0.22), Vector3(0, -0.03, 0.3), Color(0.35, 0.22, 0.12))
	_part(gun, Vector3(0.02, 0.05, 0.02), Vector3(0, 0.08, -0.15), metal)
	return gun

## Gunshot synthesised as decaying noise, so no audio files are needed.
static func make_shot() -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(3300)
	for i in bytes.size():
		bytes.encode_s8(i, int(randf_range(-110, 110) * exp(-i / 600.0)))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = 22050
	wav.data = bytes
	return wav
