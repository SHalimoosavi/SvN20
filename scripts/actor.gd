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
var head := Node3D.new()
var shape := CollisionShape3D.new()
var mesh := MeshInstance3D.new()

func setup(label: String, color: Color) -> void:
	display_name = label
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	var body := CapsuleMesh.new()
	body.radius = 0.4
	body.height = 1.8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	body.material = mat
	mesh.mesh = body
	mesh.position.y = 0.9
	add_child(mesh)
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
	mesh.position.y = shape.position.y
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
	var spread: float = w.spread * (0.4 if cmd.aim else 1.0)
	for i in int(w.pellets):
		var d := -head.global_basis.z + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))
		var from := head.global_position
		var query := PhysicsRayQueryParameters3D.create(from, from + d.normalized() * 80.0, 0xFFFFFFFF, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit and hit.collider is Actor:
			(hit.collider as Actor).damage(w.dmg, self)
			hit_landed.emit()
	pitch = clampf(pitch + w.kick, -1.4, 1.4)

func damage(amount: int, from: Actor) -> void:
	if not alive:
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
	alive = true
	visible = true
	shape.set_deferred("disabled", false)
