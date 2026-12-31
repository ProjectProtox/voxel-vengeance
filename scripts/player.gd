class_name VoxelPlayer
extends CharacterBody3D

signal died(victim: VoxelPlayer, killer: VoxelPlayer, hit_zone: String)
signal health_changed(value: int)
signal ammo_changed(magazine: int, reserve: int, is_reloading: bool)
signal fired(shooter: VoxelPlayer, start: Vector3, end: Vector3, hit_something: bool)
signal hit_confirmed(zone: String, lethal: bool)
signal melee_performed(attacker: VoxelPlayer, hit_target: bool)
signal footstep_made(source: VoxelPlayer, loudness: float, hearing_distance: float)

const WALK_SPEED := 6.1
const SPRINT_SPEED := 9.0
const CROUCH_SPEED := 3.25
const JUMP_VELOCITY := 8.35
const LOOK_SPEED := 2.75
const MOUSE_SENSITIVITY := 0.00175
const MAGAZINE_SIZE := 7
const MAX_RESERVE := 42
const FIRE_INTERVAL := 0.255
const RELOAD_TIME := 1.35
const MELEE_INTERVAL := 0.68
const RECOIL_RESET_TIME := 0.72
const RECOIL_PATTERN := [
	Vector2(0.00, 2.75), Vector2(0.25, 3.10), Vector2(-0.40, 3.35),
	Vector2(0.60, 3.55), Vector2(-0.72, 3.72), Vector2(0.84, 3.95),
	Vector2(-0.55, 4.15),
]

var player_index := 0
var controller_device := -1
var control_enabled := false
var alive := true
var health := 100
var magazine := MAGAZINE_SIZE
var reserve_ammo := 14
var yaw := 0.0
var pitch := 0.0
var crouching := false
var sprinting := false
var reloading := false
var speed_buff_left := 0.0
var mega_jump_left := 0.0

var _fire_cooldown := 0.0
var _melee_cooldown := 0.0
var _reload_left := 0.0
var _since_last_shot := 10.0
var _recoil_index := 0
var _shot_number := 0
var _step_clock := 0.0
var _previous_shoot := false
var _previous_jump := false
var _previous_reload := false
var _previous_melee := false
var _step_number := 0
var _visual_root: Node3D
var _collision: CollisionShape3D
var _gun_audio: AudioStreamPlayer3D
var _step_audio: AudioStreamPlayer3D
var _utility_audio: AudioStreamPlayer
var _melee_audio: AudioStreamPlayer3D
var _step_sounds: Array[AudioStreamWAV] = []


func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	floor_snap_length = 0.28
	floor_max_angle = deg_to_rad(52.0)
	_build_collision()
	_build_character_visual()
	_build_audio()


func setup(index: int, device: int, spawn_position: Vector3, spawn_yaw: float) -> void:
	player_index = index
	controller_device = device
	health = 100
	alive = true
	magazine = MAGAZINE_SIZE
	reserve_ammo = 14
	reloading = false
	speed_buff_left = 0.0
	mega_jump_left = 0.0
	global_position = spawn_position
	yaw = spawn_yaw
	rotation.y = yaw
	_apply_character_identity()
	health_changed.emit(health)
	ammo_changed.emit(magazine, reserve_ammo, false)


func _physics_process(delta: float) -> void:
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_melee_cooldown = maxf(0.0, _melee_cooldown - delta)
	speed_buff_left = maxf(0.0, speed_buff_left - delta)
	mega_jump_left = maxf(0.0, mega_jump_left - delta)
	_since_last_shot += delta
	if _since_last_shot > RECOIL_RESET_TIME:
		_recoil_index = 0

	if reloading:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_finish_reload()

	if not alive:
		velocity = Vector3.ZERO
		return

	var input_state := _read_input() if control_enabled else {
		"move": Vector2.ZERO, "look": Vector2.ZERO, "shoot": false,
		"jump": false, "crouch": false, "sprint": false, "reload": false, "melee": false,
	}
	_handle_look(input_state.look, delta)
	_handle_actions(input_state)
	_handle_movement(input_state.move, delta)
	_handle_footsteps(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not control_enabled or not alive or player_index != 0:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * MOUSE_SENSITIVITY
		pitch = clampf(pitch - event.relative.y * MOUSE_SENSITIVITY, deg_to_rad(-78.0), deg_to_rad(78.0))


func _read_input() -> Dictionary:
	var move := Vector2.ZERO
	var look := Vector2.ZERO
	var shoot := false
	var jump := false
	var crouch := false
	var sprint := false
	var reload := false
	var melee := false

	if player_index == 0:
		move.x += float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
		move.y += float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
		shoot = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		jump = Input.is_key_pressed(KEY_SPACE)
		crouch = Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C)
		sprint = Input.is_key_pressed(KEY_SHIFT)
		reload = Input.is_key_pressed(KEY_R)
		melee = Input.is_key_pressed(KEY_Q)
	else:
		move.x += float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))
		move.y += float(Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_UP))
		look.x += float(Input.is_key_pressed(KEY_L)) - float(Input.is_key_pressed(KEY_J))
		look.y += float(Input.is_key_pressed(KEY_K)) - float(Input.is_key_pressed(KEY_I))
		shoot = Input.is_key_pressed(KEY_M)
		jump = Input.is_key_pressed(KEY_N)
		crouch = Input.is_key_pressed(KEY_COMMA)
		sprint = Input.is_key_pressed(KEY_SHIFT)
		reload = Input.is_key_pressed(KEY_U)
		melee = Input.is_key_pressed(KEY_O)

	if controller_device >= 0 and Input.get_connected_joypads().has(controller_device):
		var stick := Vector2(
			Input.get_joy_axis(controller_device, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(controller_device, JOY_AXIS_LEFT_Y)
		)
		var aim_stick := Vector2(
			Input.get_joy_axis(controller_device, JOY_AXIS_RIGHT_X),
			Input.get_joy_axis(controller_device, JOY_AXIS_RIGHT_Y)
		)
		move += _filtered_stick(stick)
		look += _filtered_stick(aim_stick)
		shoot = shoot or Input.get_joy_axis(controller_device, JOY_AXIS_TRIGGER_RIGHT) > 0.42
		jump = jump or Input.is_joy_button_pressed(controller_device, JOY_BUTTON_A)
		crouch = crouch or Input.is_joy_button_pressed(controller_device, JOY_BUTTON_B)
		sprint = sprint or Input.is_joy_button_pressed(controller_device, JOY_BUTTON_LEFT_SHOULDER)
		reload = reload or Input.is_joy_button_pressed(controller_device, JOY_BUTTON_X)
		melee = melee or Input.is_joy_button_pressed(controller_device, JOY_BUTTON_LEFT_STICK)

	if move.length() > 1.0:
		move = move.normalized()
	return {
		"move": move, "look": look, "shoot": shoot, "jump": jump,
		"crouch": crouch, "sprint": sprint, "reload": reload, "melee": melee,
	}


func _filtered_stick(value: Vector2) -> Vector2:
	var length := value.length()
	if length < 0.18:
		return Vector2.ZERO
	var strength := pow((length - 0.18) / 0.82, 1.35)
	return value.normalized() * clampf(strength, 0.0, 1.0)


func _handle_look(stick: Vector2, delta: float) -> void:
	if stick == Vector2.ZERO:
		return
	var aim_scale := _aim_slowdown()
	yaw -= stick.x * LOOK_SPEED * delta * aim_scale
	pitch = clampf(pitch - stick.y * LOOK_SPEED * delta * 0.78 * aim_scale, deg_to_rad(-78.0), deg_to_rad(78.0))


func _aim_slowdown() -> float:
	# Mild friction only: it slows the stick close to a target but never moves the aim itself.
	var opponent := _find_opponent()
	if opponent == null or not opponent.alive:
		return 1.0
	var eye := get_eye_position()
	var toward := (opponent.global_position + Vector3.UP * 1.1 - eye).normalized()
	var alignment := toward.dot(get_aim_direction())
	return 0.58 if alignment > 0.985 else 1.0


func _find_opponent() -> VoxelPlayer:
	for node in get_tree().get_nodes_in_group("combatants"):
		if node != self and node is VoxelPlayer:
			return node
	return null


func _handle_actions(state: Dictionary) -> void:
	crouching = state.crouch
	sprinting = state.sprint and not crouching and state.move.y < 0.35
	if state.reload and not _previous_reload:
		_start_reload()
	if state.jump and not _previous_jump and is_on_floor() and not crouching:
		velocity.y = JUMP_VELOCITY * (1.65 if mega_jump_left > 0.0 else 1.0)
	if state.shoot and not _previous_shoot:
		_try_fire()
	if state.melee and not _previous_melee:
		_try_melee()
	_previous_shoot = state.shoot
	_previous_jump = state.jump
	_previous_reload = state.reload
	_previous_melee = state.melee


func _handle_movement(move_input: Vector2, delta: float) -> void:
	rotation.y = yaw
	var basis_forward := -transform.basis.z
	var basis_right := transform.basis.x
	var desired_direction := (basis_right * move_input.x + basis_forward * -move_input.y)
	desired_direction.y = 0.0
	if desired_direction.length_squared() > 1.0:
		desired_direction = desired_direction.normalized()
	var target_speed := CROUCH_SPEED if crouching else (SPRINT_SPEED if sprinting else WALK_SPEED)
	if speed_buff_left > 0.0:
		target_speed *= 1.55
	var target_velocity := desired_direction * target_speed
	var acceleration := 34.0 if is_on_floor() else 10.0
	velocity.x = move_toward(velocity.x, target_velocity.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target_velocity.z, acceleration * delta)
	if not is_on_floor():
		velocity.y -= float(ProjectSettings.get_setting("physics/3d/default_gravity")) * delta
	elif velocity.y < 0.0:
		velocity.y = -0.4

	if is_on_floor() and desired_direction.length_squared() > 0.15:
		_try_automatic_mantle(desired_direction)
	move_and_slide()


func _try_automatic_mantle(direction: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var low_from := global_position + Vector3.UP * 0.48
	var low_query := PhysicsRayQueryParameters3D.create(low_from, low_from + direction.normalized() * 0.72, 1, [get_rid()])
	var low_hit := space.intersect_ray(low_query)
	if low_hit.is_empty():
		return
	var high_from := global_position + Vector3.UP * 1.38
	var high_query := PhysicsRayQueryParameters3D.create(high_from, high_from + direction.normalized() * 0.82, 1, [get_rid()])
	if space.intersect_ray(high_query).is_empty():
		velocity.y = maxf(velocity.y, 5.4)


func _handle_footsteps(delta: float) -> void:
	if crouching or not is_on_floor() or Vector2(velocity.x, velocity.z).length() < 1.25:
		_step_clock = minf(_step_clock, 0.16)
		return
	_step_clock -= delta
	if _step_clock <= 0.0:
		_step_clock = 0.27 if sprinting else 0.42
		_step_number += 1
		_step_audio.stream = _step_sounds[_step_number % _step_sounds.size()]
		_step_audio.volume_db = 1.5 if sprinting else -3.0
		_step_audio.pitch_scale = 1.05 if sprinting else 0.94 + (_step_number % 3) * 0.045
		_step_audio.play()
		footstep_made.emit(self, 1.0 if sprinting else 0.72, 32.0 if sprinting else 23.0)


func _try_melee() -> void:
	if _melee_cooldown > 0.0 or reloading:
		return
	_melee_cooldown = MELEE_INTERVAL
	_fire_cooldown = maxf(_fire_cooldown, 0.42)
	var origin := get_eye_position()
	var direction := get_aim_direction()
	var hit_target := false
	var target := _find_opponent()
	if target != null and target.alive:
		var target_point := target.global_position + Vector3.UP * 1.05
		var toward_target := target_point - origin
		var in_reach := toward_target.length() <= 2.65 and direction.dot(toward_target.normalized()) > 0.52
		var query := PhysicsRayQueryParameters3D.create(origin, target_point, 1, [get_rid()])
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var result := get_world_3d().direct_space_state.intersect_ray(query)
		# An empty ray means no wall blocks the short melee arc; ending inside the
		# opponent's capsule may legitimately produce no surface intersection.
		var has_line_of_sight: bool = result.is_empty() or result.collider == target
		if in_reach and has_line_of_sight:
			hit_target = true
			var target_forward := target.get_aim_direction()
			target_forward.y = 0.0
			target_forward = target_forward.normalized()
			var toward_attacker := global_position - target.global_position
			toward_attacker.y = 0.0
			toward_attacker = toward_attacker.normalized()
			var backstab := target_forward.dot(toward_attacker) < -0.55
			var zone := "RÜCKENSTICH" if backstab else "MESSER"
			var lethal: bool = target.take_damage(120 if backstab else 68, self, zone)
			hit_confirmed.emit(zone, lethal)
	_melee_audio.play()
	melee_performed.emit(self, hit_target)


func _try_fire() -> void:
	if _fire_cooldown > 0.0 or reloading:
		return
	if magazine <= 0:
		_utility_audio.stream = AudioFactory.empty_click()
		_utility_audio.play()
		_fire_cooldown = 0.18
		return
	magazine -= 1
	_fire_cooldown = FIRE_INTERVAL
	_shot_number += 1
	ammo_changed.emit(magazine, reserve_ammo, false)

	if _since_last_shot > RECOIL_RESET_TIME:
		_recoil_index = 0
	var shot_basis := _view_basis()
	var direction := -shot_basis.z
	var spread := _current_spread_radians()
	var pattern_angle := float(_shot_number * 2.399963)
	direction = (direction + shot_basis.x * cos(pattern_angle) * spread + shot_basis.y * sin(pattern_angle) * spread).normalized()
	var origin := get_eye_position()
	var end := origin + direction * 120.0
	var query := PhysicsRayQueryParameters3D.create(origin, end, 1, [get_rid()])
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	var hit_something := not result.is_empty()
	if hit_something:
		end = result.position
		var target := result.collider as VoxelPlayer
		if target != null and target.alive:
			var zone := _zone_from_hit_height(result.position.y - target.global_position.y)
			var damage := _damage_for_zone(zone)
			var lethal: bool = target.take_damage(damage, self, zone)
			hit_confirmed.emit(zone, lethal)
	fired.emit(self, origin, end, hit_something)
	_gun_audio.play()
	_apply_recoil()


func _current_spread_radians() -> float:
	if not is_on_floor():
		return deg_to_rad(1.85)
	if sprinting:
		return deg_to_rad(1.05)
	if Vector2(velocity.x, velocity.z).length() > 1.5:
		return deg_to_rad(0.42)
	if crouching:
		return deg_to_rad(0.045)
	return deg_to_rad(0.075)


func _apply_recoil() -> void:
	var kick: Vector2 = RECOIL_PATTERN[mini(_recoil_index, RECOIL_PATTERN.size() - 1)]
	yaw += deg_to_rad(kick.x)
	pitch = clampf(pitch + deg_to_rad(kick.y), deg_to_rad(-78.0), deg_to_rad(78.0))
	_recoil_index = mini(_recoil_index + 1, RECOIL_PATTERN.size() - 1)
	_since_last_shot = 0.0


func _zone_from_hit_height(height: float) -> String:
	if height >= 1.43:
		return "KOPF"
	if height >= 0.96:
		return "OBERKÖRPER"
	if height >= 0.58:
		return "BAUCH"
	return "GLIEDMASSEN"


func _damage_for_zone(zone: String) -> int:
	match zone:
		"KOPF": return 120
		"OBERKÖRPER": return 62
		"BAUCH": return 47
		_: return 34


func take_damage(amount: int, attacker: VoxelPlayer, zone: String) -> bool:
	if not alive:
		return false
	health = maxi(0, health - amount)
	health_changed.emit(health)
	if health <= 0:
		alive = false
		control_enabled = false
		var tween := create_tween()
		tween.tween_property(_visual_root, "rotation:z", 1.35 if player_index == 0 else -1.35, 0.28).set_trans(Tween.TRANS_BACK)
		died.emit(self, attacker, zone)
		return true
	return false


func _start_reload() -> void:
	if reloading or magazine >= MAGAZINE_SIZE or reserve_ammo <= 0:
		return
	reloading = true
	_reload_left = RELOAD_TIME
	_utility_audio.stream = AudioFactory.reload_sound()
	_utility_audio.play()
	ammo_changed.emit(magazine, reserve_ammo, true)


func _finish_reload() -> void:
	var needed := MAGAZINE_SIZE - magazine
	var moved := mini(needed, reserve_ammo)
	magazine += moved
	reserve_ammo -= moved
	reloading = false
	ammo_changed.emit(magazine, reserve_ammo, false)


func add_ammo(amount: int) -> bool:
	if reserve_ammo >= MAX_RESERVE or not alive:
		return false
	reserve_ammo = mini(MAX_RESERVE, reserve_ammo + amount)
	_utility_audio.stream = AudioFactory.pickup()
	_utility_audio.play()
	ammo_changed.emit(magazine, reserve_ammo, reloading)
	return true


func apply_powerup(type_name: String, duration: float) -> void:
	if type_name == PowerupPickup.MEGA_JUMP:
		mega_jump_left = maxf(mega_jump_left, duration)
	elif type_name == PowerupPickup.SPEED_BUFF:
		speed_buff_left = maxf(speed_buff_left, duration)
	_utility_audio.stream = AudioFactory.pickup()
	_utility_audio.play()


func get_reload_progress() -> float:
	if not reloading:
		return 0.0
	return clampf(1.0 - _reload_left / RELOAD_TIME, 0.0, 1.0)


func get_eye_position() -> Vector3:
	return global_position + Vector3.UP * (1.16 if crouching else 1.57)


func get_view_transform() -> Transform3D:
	return Transform3D(_view_basis(), get_eye_position())


func get_aim_direction() -> Vector3:
	return -_view_basis().z


func _view_basis() -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)


func _build_collision() -> void:
	_collision = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.8
	_collision.shape = capsule
	_collision.position.y = 0.9
	add_child(_collision)


func _build_character_visual() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)
	_add_body_box(Vector3(0.64, 0.72, 0.34), Vector3(0.0, 1.06, 0.0), Color.WHITE)
	_add_body_box(Vector3(0.53, 0.53, 0.53), Vector3(0.0, 1.65, 0.0), Color.WHITE)
	_add_body_box(Vector3(0.23, 0.72, 0.25), Vector3(-0.17, 0.36, 0.0), Color("172239"))
	_add_body_box(Vector3(0.23, 0.72, 0.25), Vector3(0.17, 0.36, 0.0), Color("172239"))
	_add_body_box(Vector3(0.19, 0.68, 0.2), Vector3(-0.43, 1.04, 0.0), Color.WHITE)
	_add_body_box(Vector3(0.19, 0.68, 0.2), Vector3(0.43, 1.04, 0.0), Color.WHITE)
	# World-model pistol, visible to the opponent only through camera layer masks.
	_add_body_box(Vector3(0.16, 0.22, 0.62), Vector3(0.3, 1.15, -0.43), Color("151822"), 0.18, 0.78)


func _add_body_box(size: Vector3, at: Vector3, color: Color, roughness := 0.58, metallic := 0.08) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	mesh_instance.material_override = material
	_visual_root.add_child(mesh_instance)


func _apply_character_identity() -> void:
	add_to_group("combatants")
	var identity_color := Color("35c7e8") if player_index == 0 else Color("ff6b5f")
	for child in _visual_root.get_children():
		if child is MeshInstance3D:
			child.set_layer_mask_value(1, false)
			child.set_layer_mask_value(4 + player_index, true)
	# Torso and head inherit the team color while legs and gun stay dark.
	for index in [0, 1, 4, 5]:
		var mesh_instance := _visual_root.get_child(index) as MeshInstance3D
		var material := mesh_instance.material_override.duplicate() as StandardMaterial3D
		material.albedo_color = identity_color
		mesh_instance.material_override = material


func _build_audio() -> void:
	for i in 4:
		_step_sounds.append(AudioFactory.footstep(i))
	_gun_audio = AudioStreamPlayer3D.new()
	_gun_audio.stream = AudioFactory.gunshot()
	_gun_audio.max_distance = 95.0
	_gun_audio.unit_size = 10.0
	_gun_audio.volume_db = 2.0
	add_child(_gun_audio)
	_step_audio = AudioStreamPlayer3D.new()
	_step_audio.max_distance = 28.0
	_step_audio.unit_size = 5.5
	_step_audio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(_step_audio)
	_melee_audio = AudioStreamPlayer3D.new()
	_melee_audio.stream = AudioFactory.melee_swing()
	_melee_audio.max_distance = 18.0
	_melee_audio.unit_size = 4.0
	add_child(_melee_audio)
	_utility_audio = AudioStreamPlayer.new()
	_utility_audio.volume_db = -2.0
	add_child(_utility_audio)
