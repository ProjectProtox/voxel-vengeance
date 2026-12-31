class_name AmmoPickup
extends Area3D

var base_y := 0.0
var phase := 0.0
var collected := false
var visual_root: Node3D
var pickup_audio: AudioStreamPlayer3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	base_y = position.y
	phase = randf() * TAU
	_build_visual()
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if collected:
		return
	visual_root.rotation.y += delta * 1.35
	visual_root.position.y = sin(Time.get_ticks_msec() * 0.0025 + phase) * 0.13


func _build_visual() -> void:
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.25, 1.1, 1.25)
	shape_node.shape = shape
	shape_node.position.y = 0.55
	add_child(shape_node)

	visual_root = Node3D.new()
	visual_root.position.y = 0.5
	add_child(visual_root)

	var cyan := _material(Color("35e7ff"), 0.18, 0.18, true)
	var navy := _material(Color("10243f"), 0.72, 0.05)
	_add_box(visual_root, Vector3(1.0, 0.65, 0.72), Vector3.ZERO, navy)
	_add_box(visual_root, Vector3(0.78, 0.5, 0.8), Vector3.ZERO, cyan)
	for x in [-0.27, 0.0, 0.27]:
		_add_box(visual_root, Vector3(0.13, 0.74, 0.13), Vector3(x, 0.02, -0.48), cyan)

	var label := Label3D.new()
	label.text = "7 SCHUSS"
	label.font_size = 34
	label.outline_size = 8
	label.modulate = Color("bffaff")
	label.position = Vector3(0.0, 1.1, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	visual_root.add_child(label)

	pickup_audio = AudioStreamPlayer3D.new()
	pickup_audio.stream = AudioFactory.pickup()
	pickup_audio.max_distance = 18.0
	pickup_audio.unit_size = 4.0
	add_child(pickup_audio)


func _material(color: Color, roughness: float, metallic: float, emission := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	if emission:
		material.emission_enabled = true
		material.emission = color * 1.6
		material.emission_energy_multiplier = 2.2
	return material


func _add_box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.position = at
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)


func _on_body_entered(body: Node3D) -> void:
	if collected or not body.has_method("add_ammo"):
		return
	if not body.add_ammo(7):
		return
	collected = true
	monitoring = false
	visual_root.hide()
	pickup_audio.play()
	await get_tree().create_timer(0.35).timeout
	queue_free()
