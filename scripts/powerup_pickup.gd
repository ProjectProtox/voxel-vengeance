class_name PowerupPickup
extends Area3D

const MEGA_JUMP := "MEGA_JUMP"
const SPEED_BUFF := "SPEED_BUFF"

var powerup_type := MEGA_JUMP
var collected := false
var visual_root: Node3D
var pickup_audio: AudioStreamPlayer3D
var phase := 0.0


func setup(type_name: String) -> void:
	powerup_type = type_name


func _ready() -> void:
	add_to_group("round_powerup")
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	phase = randf() * TAU
	_build_visual()
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if collected:
		return
	visual_root.rotation.y += delta * 1.8
	visual_root.position.y = 0.72 + sin(Time.get_ticks_msec() * 0.003 + phase) * 0.14


func _build_visual() -> void:
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.72
	shape.height = 1.5
	collision.shape = shape
	collision.position.y = 0.75
	add_child(collision)

	visual_root = Node3D.new()
	add_child(visual_root)
	var color := Color("ae62ff") if powerup_type == MEGA_JUMP else Color("55f28c")
	var glow := _material(color, true)
	var dark := _material(Color("142039"), false)
	_add_box(Vector3(0.9, 0.9, 0.9), Vector3.ZERO, dark)
	_add_box(Vector3(0.65, 0.65, 0.65), Vector3.ZERO, glow)
	if powerup_type == MEGA_JUMP:
		_add_box(Vector3(0.16, 0.82, 0.16), Vector3(0.0, 0.0, -0.48), glow)
		_add_box(Vector3(0.55, 0.16, 0.16), Vector3(0.0, 0.3, -0.48), glow)
	else:
		_add_box(Vector3(0.75, 0.14, 0.14), Vector3(0.0, 0.22, -0.48), glow)
		_add_box(Vector3(0.55, 0.14, 0.14), Vector3(0.1, -0.06, -0.48), glow)
		_add_box(Vector3(0.35, 0.14, 0.14), Vector3(0.2, -0.34, -0.48), glow)

	var label := Label3D.new()
	label.text = "MEGA JUMP" if powerup_type == MEGA_JUMP else "SPEED BOOST"
	label.font_size = 32
	label.outline_size = 8
	label.modulate = color
	label.position = Vector3(0.0, 1.05, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	visual_root.add_child(label)

	pickup_audio = AudioStreamPlayer3D.new()
	pickup_audio.stream = AudioFactory.pickup()
	pickup_audio.max_distance = 22.0
	pickup_audio.unit_size = 5.0
	add_child(pickup_audio)


func _material(color: Color, emission: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.32 if emission else 0.72
	material.metallic = 0.25
	if emission:
		material.emission_enabled = true
		material.emission = color * 1.8
		material.emission_energy_multiplier = 2.4
	return material


func _add_box(size: Vector3, at: Vector3, material: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.position = at
	mesh_instance.material_override = material
	visual_root.add_child(mesh_instance)


func _on_body_entered(body: Node3D) -> void:
	if collected or not body.has_method("apply_powerup"):
		return
	collected = true
	monitoring = false
	visual_root.hide()
	body.apply_powerup(powerup_type, 10.0)
	pickup_audio.play()
	await get_tree().create_timer(0.35).timeout
	queue_free()
