class_name Soldier
extends Node3D
## Animated CC0 human. Upper body holds an aim pose while the legs play locomotion.
const UPPER := ["spine_", "neck", "Head", "clavicle", "upperarm", "lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky"]
var player: AnimationPlayer
var skeleton: Skeleton3D
var shirt := Color(0.3, 0.34, 0.2)
var aim := AimModifier.new()

class AimModifier extends SkeletonModifier3D:
	var pitch := 0.0
	func _process_modification() -> void:
		var sk := get_skeleton()
		var bone := sk.find_bone("spine_02")
		var pose := sk.get_bone_global_pose(bone)
		pose.basis = Basis(Vector3.RIGHT, -pitch) * pose.basis
		sk.set_bone_global_pose(bone, pose)

func _ready() -> void:
	var model: Node3D = load("res://assets/char/Superhero_Male_FullBody.gltf").instantiate()
	model.rotation.y = PI
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	skeleton.add_child(aim)
	player = AnimationPlayer.new()
	model.add_child(player)
	var lib: AnimationLibrary = load("res://assets/anims.res").duplicate()
	var pose := lib.get_animation("Pistol_Aim_Neutral")
	for n: String in ["Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle", "Crouch_Fwd", "Jump"]:
		var mix: Animation = lib.get_animation(n).duplicate()
		for t in range(mix.get_track_count() - 1, -1, -1):
			var path := mix.track_get_path(t)
			if UPPER.any(func(u: String) -> bool: return String(path.get_concatenated_subnames()).begins_with(u)):
				mix.remove_track(t)
		for t in pose.get_track_count():
			var path := pose.track_get_path(t)
			if UPPER.any(func(u: String) -> bool: return String(path.get_concatenated_subnames()).begins_with(u)):
				pose.copy_track(t, mix)
		lib.add_animation("armed_" + n, mix)
	player.add_animation_library("", lib)
	dress()

func animate(actor: Actor) -> void:
	aim.active = actor.alive
	aim.pitch = actor.pitch
	if not actor.alive:
		return
	var speed := Vector2(actor.velocity.x, actor.velocity.z).length()
	var n := "Idle" if speed < 0.3 else ("Walk" if speed < 3.0 else ("Jog_Fwd" if speed < 6.0 else "Sprint"))
	if actor.cmd.crouch:
		n = "Crouch_Idle" if speed < 0.3 else "Crouch_Fwd"
	elif not actor.is_on_floor():
		n = "Jump"
	n = "Pistol_Reload" if actor.reloading > 0.0 and speed < 0.3 else "armed_" + n
	if player.current_animation != n:
		player.play(n, 0.2)

func die() -> void:
	aim.active = false
	rotation.y = randf_range(-0.8, 0.8)
	player.play("Death01", 0.15, randf_range(0.8, 1.3))

## The free base body is unclothed, so a uniform is painted on by vertex height (T-pose).
func dress() -> void:
	for mi: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		var box := mi.mesh.get_aabb()
		if box.size.y < 1.0:
			continue
		var out := ArrayMesh.new()
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var colors := PackedColorArray()
			for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				var h := (v.y - box.position.y) / box.size.y
				var skin := h > 0.85 or absf(v.x) > box.size.x * 0.4
				colors.append(Color(0.62, 0.45, 0.34) if skin else (Color(0.08, 0.07, 0.06) if h < 0.09 else (shirt.darkened(0.5) if h < 0.54 else shirt)))
			arrays[Mesh.ARRAY_COLOR] = colors
			var flags := (mi.mesh as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
			var mat := StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			mat.roughness = 0.9
			out.surface_set_material(s, mat)
		mi.mesh = out
