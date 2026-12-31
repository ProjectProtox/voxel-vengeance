class_name ArenaGenerator
extends Node3D

const HALF_X := 26.0
const HALF_Z := 18.0

var spawn_points := [Vector3(-21.5, 0.22, 0.0), Vector3(21.5, 0.22, 0.0)]
var spawn_yaws := [-PI * 0.5, PI * 0.5]
var second_level_z := 0.0

var mat_floor_a: StandardMaterial3D
var mat_floor_b: StandardMaterial3D
var mat_wall: StandardMaterial3D
var mat_cover_blue: StandardMaterial3D
var mat_cover_coral: StandardMaterial3D
var mat_center: StandardMaterial3D
var mat_dark: StandardMaterial3D
var mat_neon: StandardMaterial3D


func _init() -> void:
	mat_floor_a = _material(Color("263955"), 0.82, 0.05)
	mat_floor_b = _material(Color("304765"), 0.78, 0.06)
	mat_wall = _material(Color("7a4361"), 0.7, 0.08)
	mat_cover_blue = _material(Color("168aad"), 0.62, 0.12)
	mat_cover_coral = _material(Color("e15d55"), 0.62, 0.12)
	mat_center = _material(Color("f1b93a"), 0.52, 0.14)
	mat_dark = _material(Color("111b2f"), 0.72, 0.18)
	mat_neon = _material(Color("3ee8c5"), 0.2, 0.1, true)


func generate(seed_value: int) -> void:
	_clear_now()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_build_floor()
	_build_border()
	_build_center(rng)
	_build_second_level(rng)
	_build_random_cover(rng)
	_spawn_ammo(rng)


func _clear_now() -> void:
	for child in get_children():
		child.free()


func _material(color: Color, roughness: float, metallic: float, emission := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	if emission:
		material.emission_enabled = true
		material.emission = color * 1.4
		material.emission_energy_multiplier = 2.0
	return material


func _build_floor() -> void:
	_add_collision_box(Vector3(HALF_X * 2.0, 0.4, HALF_Z * 2.0), Vector3(0.0, -0.2, 0.0), mat_dark)
	var tile_size := 4.0
	for ix in range(-6, 7):
		for iz in range(-4, 5):
			var material := mat_floor_a if (ix + iz) % 2 == 0 else mat_floor_b
			_add_visual_box(Vector3(3.88, 0.12, 3.88), Vector3(ix * tile_size, 0.025, iz * tile_size), material)
	# A luminous center line makes orientation instant in both halves of split-screen.
	for iz in range(-8, 9):
		_add_visual_box(Vector3(0.12, 0.035, 1.55), Vector3(0.0, 0.1, iz * 2.0), mat_neon)


func _build_border() -> void:
	_add_collision_box(Vector3(HALF_X * 2.0 + 1.0, 5.5, 1.0), Vector3(0.0, 2.75, -HALF_Z - 0.5), mat_wall)
	_add_collision_box(Vector3(HALF_X * 2.0 + 1.0, 5.5, 1.0), Vector3(0.0, 2.75, HALF_Z + 0.5), mat_wall)
	_add_collision_box(Vector3(1.0, 5.5, HALF_Z * 2.0), Vector3(-HALF_X - 0.5, 2.75, 0.0), mat_cover_blue)
	_add_collision_box(Vector3(1.0, 5.5, HALF_Z * 2.0), Vector3(HALF_X + 0.5, 2.75, 0.0), mat_cover_coral)
	# Chunked cap blocks give the silhouette a toy-brick rhythm.
	for x in range(-24, 25, 4):
		_add_visual_box(Vector3(2.8, 0.4, 1.22), Vector3(x, 5.65, -HALF_Z - 0.5), mat_center)
		_add_visual_box(Vector3(2.8, 0.4, 1.22), Vector3(x, 5.65, HALF_Z + 0.5), mat_center)


func _build_center(rng: RandomNumberGenerator) -> void:
	var gaps := [-10.5, -4.0, 4.0, 10.5]
	for z in gaps:
		var width := rng.randf_range(2.2, 4.1)
		var height := rng.randf_range(1.1, 2.15)
		_add_collision_box(Vector3(width, height, 1.7), Vector3(0.0, height * 0.5, z), mat_center)
	# Central overhead landmark; pillars preserve two open combat lanes.
	_add_collision_box(Vector3(1.2, 4.4, 1.2), Vector3(0.0, 2.2, -1.7), mat_dark)
	_add_collision_box(Vector3(1.2, 4.4, 1.2), Vector3(0.0, 2.2, 1.7), mat_dark)
	_add_collision_box(Vector3(4.8, 0.55, 4.8), Vector3(0.0, 4.45, 0.0), mat_center)


func _build_second_level(rng: RandomNumberGenerator) -> void:
	var z_offset := rng.randf_range(-4.5, 4.5)
	second_level_z = z_offset
	for side in [-1.0, 1.0]:
		var x: float = 10.2 * float(side)
		var side_mat := mat_cover_blue if side < 0.0 else mat_cover_coral
		_add_collision_box(Vector3(7.0, 0.5, 7.0), Vector3(x, 3.15, z_offset), side_mat)
		# Supports create useful ground-floor cover.
		for dz in [-2.6, 2.6]:
			_add_collision_box(Vector3(1.0, 3.0, 1.0), Vector3(x - 2.5 * side, 1.5, z_offset + dz), mat_dark)
		# Visible block steps sit over a continuous shallow collision ramp. This
		# preserves the toy-brick look without trapping the character on step edges.
		for step in 7:
			var h := 0.45 * (step + 1)
			var stair_x: float = x + float(side) * (8.4 - step * 0.79)
			_add_visual_box(Vector3(0.82, h, 3.0), Vector3(stair_x, h * 0.5, z_offset), side_mat)
		_add_collision_ramp(Vector3(6.95, 0.36, 3.0), Vector3(16.5 * side, 1.66, z_offset), deg_to_rad(26.55) * -side)
		# Low rails: protection without removing sight lines.
		_add_collision_box(Vector3(6.8, 0.72, 0.35), Vector3(x, 3.75, z_offset - 3.3), mat_center)
		_add_collision_box(Vector3(6.8, 0.72, 0.35), Vector3(x, 3.75, z_offset + 3.3), mat_center)


func _build_random_cover(rng: RandomNumberGenerator) -> void:
	var candidates: Array[Vector2] = []
	for x in [-20.0, -16.0, -12.0, -7.0, -3.5]:
		for z in [-13.0, -8.5, -4.5, 4.5, 8.5, 13.0]:
			if Vector2(x + 21.5, z).length() > 4.4:
				candidates.append(Vector2(x, z))
	_shuffle_with_rng(candidates, rng)
	var count := rng.randi_range(9, 12)
	for i in mini(count, candidates.size()):
		var point := candidates[i]
		var kind := rng.randi_range(0, 3)
		_build_cover_pair(Vector3(point.x, 0.0, point.y), kind, rng)


func _build_cover_pair(left_position: Vector3, kind: int, rng: RandomNumberGenerator) -> void:
	for side in [-1.0, 1.0]:
		var p := Vector3(absf(left_position.x) * side, 0.0, left_position.z)
		var material := mat_cover_blue if side < 0.0 else mat_cover_coral
		match kind:
			0:
				_add_collision_box(Vector3(3.4, 1.25, 2.0), p + Vector3(0.0, 0.625, 0.0), material)
			1:
				_add_collision_box(Vector3(1.8, 3.2, 1.8), p + Vector3(0.0, 1.6, 0.0), material)
			2:
				_add_collision_box(Vector3(3.6, 1.75, 1.2), p + Vector3(0.0, 0.875, 0.0), material)
				_add_collision_box(Vector3(1.2, 1.75, 3.4), p + Vector3(-side * 1.2, 0.875, side * 1.05), material)
			3:
				_add_collision_box(Vector3(3.0, 1.05, 2.5), p + Vector3(0.0, 0.525, 0.0), material)
				_add_collision_box(Vector3(1.65, 1.1, 1.65), p + Vector3(0.0, 1.6, 0.0), mat_center)


func _spawn_ammo(rng: RandomNumberGenerator) -> void:
	var left_positions := [
		Vector3(-18.0, 0.12, -11.5),
		Vector3(-13.0, 0.12, 11.8),
		Vector3(-5.0, 0.12, -2.8),
	]
	_shuffle_with_rng(left_positions, rng)
	for left in left_positions:
		for side in [-1.0, 1.0]:
			var pickup := AmmoPickup.new()
			pickup.position = Vector3(absf(left.x) * side, left.y, left.z)
			add_child(pickup)
	# A contested central pickup rewards taking a risk.
	var center_pickup := AmmoPickup.new()
	center_pickup.position = Vector3(0.0, 0.12, 7.0 if rng.randf() > 0.5 else -7.0)
	add_child(center_pickup)


func spawn_round_powerup(type_name: String, seed_value: int) -> PowerupPickup:
	# Exactly one contested pickup: x=0 guarantees equal travel distance.
	var pickup := PowerupPickup.new()
	pickup.setup(type_name)
	var spawn_z := 14.2 if abs(seed_value) % 2 == 0 else -14.2
	pickup.position = Vector3(0.0, 0.12, spawn_z)
	add_child(pickup)
	return pickup


func _add_visual_box(size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.position = at
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mesh_instance)
	return mesh_instance


func _add_collision_box(size: Vector3, at: Vector3, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	body.collision_layer = 1
	body.collision_mask = 1
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.add_child(mesh_instance)
	add_child(body)
	return body


func _add_collision_ramp(size: Vector3, at: Vector3, rotation_z: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	body.rotation.z = rotation_z
	body.collision_layer = 1
	body.collision_mask = 1
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return body


func _shuffle_with_rng(values: Array, rng: RandomNumberGenerator) -> void:
	for index in range(values.size() - 1, 0, -1):
		var swap_index := rng.randi_range(0, index)
		var temporary = values[index]
		values[index] = values[swap_index]
		values[swap_index] = temporary
