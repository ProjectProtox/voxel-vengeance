extends Node

const PlayerScript := preload("res://scripts/player.gd")
const ArenaScript := preload("res://scripts/arena_generator.gd")

const COLOR_BG := Color("07101f")
const COLOR_PANEL := Color("111d31")
const COLOR_CYAN := Color("35e7ff")
const COLOR_CORAL := Color("ff6b5f")
const COLOR_GOLD := Color("f5c451")
const COLOR_TEXT := Color("edf7ff")
const POWERUP_SPAWN_DELAY := 8.0

var menu_root: Control
var controller_label: Label
var start_button: Button
var split_root: HBoxContainer
var pause_root: Control
var match_root: Control
var world_root: Node3D
var arena: ArenaGenerator
var viewports: Array[SubViewport] = []
var cameras: Array[Camera3D] = []
var listeners: Array[AudioListener3D] = []
var viewmodels: Array[Node3D] = []
var viewmodel_magazines: Array[MeshInstance3D] = []
var viewmodel_knives: Array[Node3D] = []
var muzzle_lights: Array[OmniLight3D] = []
var muzzle_times := [0.0, 0.0]
var viewmodel_kicks := [0.0, 0.0]
var knife_times := [0.0, 0.0]
var huds: Array[Dictionary] = []
var players: Array[VoxelPlayer] = []
var assigned_devices := [-1, -1]
var scores := [0, 0]
var current_round := 1
var current_seed := 0
var round_active := false
var game_running := false
var round_token := 0
var _controller_refresh_clock := 0.0
var music_player: AudioStreamPlayer


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_start_music()
	_build_main_menu()
	_assign_controllers()
	if "--smoke-test" in OS.get_cmdline_user_args():
		call_deferred("_run_smoke_test")


func _run_smoke_test() -> void:
	_start_new_match()
	await get_tree().create_timer(2.9).timeout
	if players.size() != 2 or viewports.size() != 2 or not round_active:
		push_error("SMOKE_TEST_FAIL: match did not become active")
		get_tree().quit(2)
		return
	if arena.get_child_count() < 100:
		push_error("SMOKE_TEST_FAIL: procedural arena is incomplete")
		get_tree().quit(3)
		return
	players[1].take_damage(120, players[0], "KOPF")
	await get_tree().create_timer(3.5).timeout
	if current_round != 2 or scores[0] != 1:
		push_error("SMOKE_TEST_FAIL: round transition or scoring failed")
		get_tree().quit(4)
		return
	if players[0].health != 100 or players[1].health != 100:
		push_error("SMOKE_TEST_FAIL: players did not restart with 100 health")
		get_tree().quit(5)
		return
	await get_tree().create_timer(2.9).timeout
	if not get_tree().get_nodes_in_group("round_powerup").is_empty():
		push_error("SMOKE_TEST_FAIL: a powerup existed at round start")
		get_tree().quit(6)
		return
	var climber := players[0]
	climber.control_enabled = false
	climber.set_physics_process(false)
	climber.global_position = Vector3(19.8, 0.28, arena.second_level_z)
	climber.velocity = Vector3.ZERO
	await get_tree().physics_frame
	for _step in 215:
		climber.velocity = Vector3(-5.0, -0.55, 0.0)
		climber.move_and_slide()
		await get_tree().physics_frame
	var reached_upper_level := climber.global_position.y > 2.75
	climber.set_physics_process(true)
	if not reached_upper_level:
		push_error("SMOKE_TEST_FAIL: staircase ramp was not climbable (height=%.2f)" % climber.global_position.y)
		get_tree().quit(8)
		return
	players[0].apply_powerup(PowerupPickup.MEGA_JUMP, 10.0)
	players[0].apply_powerup(PowerupPickup.SPEED_BUFF, 10.0)
	if players[0].mega_jump_left <= 9.0 or players[0].speed_buff_left <= 9.0:
		push_error("SMOKE_TEST_FAIL: powerups were not applied")
		get_tree().quit(9)
		return
	players[0].magazine = 6
	players[0]._start_reload()
	await get_tree().create_timer(0.35).timeout
	if not players[0].reloading or players[0].get_reload_progress() <= 0.1 or absf(viewmodels[0].rotation.z) <= 0.1 or viewmodel_magazines[0].position.y >= -0.2:
		push_error("SMOKE_TEST_FAIL: reload animation did not move weapon and magazine")
		get_tree().quit(10)
		return
	players[0]._finish_reload()
	if music_player == null or not music_player.playing:
		push_error("SMOKE_TEST_FAIL: 8-bit background music is not playing")
		get_tree().quit(11)
		return
	# The preceding ramp/reload checks consume roughly 2 seconds. Waiting another
	# 6.25 verifies the real eight-second round timer rather than a direct spawn.
	await get_tree().create_timer(6.25).timeout
	if get_tree().get_nodes_in_group("round_powerup").size() != 1:
		push_error("SMOKE_TEST_FAIL: exactly one delayed powerup was not spawned")
		get_tree().quit(12)
		return
	players[0].global_position = Vector3(21.0, 0.2, 0.0)
	players[0].yaw = 0.0
	players[1].global_position = Vector3(21.0, 0.2, -1.4)
	players[1].yaw = 0.0
	await get_tree().physics_frame
	_on_footstep_made(players[1], 1.0, 32.0)
	if (huds[0].radar as FootstepRadar).strength <= 0.0:
		push_error("SMOKE_TEST_FAIL: audible footstep radar did not pulse")
		get_tree().quit(13)
		return
	players[0]._try_melee()
	if players[1].health > 0 or knife_times[0] <= 0.0:
		push_error("SMOKE_TEST_FAIL: L3 melee/backstab flow failed (health=%d, knife_time=%.2f, distance=%.2f)" % [players[1].health, knife_times[0], players[0].global_position.distance_to(players[1].global_position)])
		get_tree().quit(14)
		return
	print("SMOKE_TEST_PASS: delayed single powerup, climbable upper level, 100 HP reset, reload, music, radar and melee are operational")
	get_tree().quit(0)


func _process(delta: float) -> void:
	_controller_refresh_clock -= delta
	if _controller_refresh_clock <= 0.0:
		_controller_refresh_clock = 0.75
		_assign_controllers()
	if not game_running:
		return
	_sync_cameras()
	_animate_viewmodels(delta)
	_update_live_hud()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		var mode := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	if not game_running:
		return
	var pause_pressed := false
	if event is InputEventKey:
		pause_pressed = event.pressed and not event.echo and event.keycode == KEY_ESCAPE
	elif event is InputEventJoypadButton:
		pause_pressed = event.pressed and event.button_index == JOY_BUTTON_START
	if pause_pressed and (match_root == null or not match_root.visible):
		_toggle_pause()


func _build_main_menu() -> void:
	menu_root = ColorRect.new()
	menu_root.color = COLOR_BG
	menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(menu_root)

	var accent_left := ColorRect.new()
	accent_left.color = Color(COLOR_CYAN, 0.14)
	accent_left.anchor_right = 0.5
	accent_left.anchor_bottom = 1.0
	menu_root.add_child(accent_left)
	var accent_right := ColorRect.new()
	accent_right.color = Color(COLOR_CORAL, 0.12)
	accent_right.anchor_left = 0.5
	accent_right.anchor_right = 1.0
	accent_right.anchor_bottom = 1.0
	menu_root.add_child(accent_right)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(860, 980)
	panel.add_theme_stylebox_override("panel", _panel_style(COLOR_PANEL, COLOR_CYAN, 3, 26))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 56)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	margin.add_child(column)

	var eyebrow := _label("LOKALER 1V1 ARENA-SHOOTER", 22, COLOR_GOLD)
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(eyebrow)
	var title := _label("VOXEL\nVENGEANCE", 86, COLOR_TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("outline_size", 14)
	title.add_theme_color_override("font_outline_color", Color("07101f"))
	column.add_child(title)
	var rule := ColorRect.new()
	rule.color = COLOR_GOLD
	rule.custom_minimum_size.y = 5
	column.add_child(rule)
	var mode := _label("BEST OF 7  •  VERTIKALER SPLITSCREEN  •  EINE WAFFE", 21, Color("a9bfd4"))
	mode.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(mode)

	controller_label = _label("Controller werden gesucht …", 24, COLOR_TEXT)
	controller_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controller_label.custom_minimum_size.y = 122
	column.add_child(controller_label)

	var help := _label(
		"8BitDo Ultimate 2C (XInput / Dongle)\n"
		+ "Linker Stick: Laufen  •  Rechter Stick: Zielen\n"
		+ "RT: Feuern  •  L3: Messer  •  A: Springen  •  B: Ducken\n"
		+ "LB: Sprinten  •  X: Nachladen  •  START: Pause",
		20, Color("b9cada")
	)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(help)

	start_button = _button("MATCH STARTEN", COLOR_CYAN)
	start_button.pressed.connect(_start_new_match)
	column.add_child(start_button)
	var quit_button := _button("SPIEL BEENDEN", Color("52667f"))
	quit_button.pressed.connect(get_tree().quit)
	column.add_child(quit_button)
	var footnote := _label("F11: Vollbild  •  Tastatur/Maus werden ebenfalls unterstützt", 17, Color("738aa1"))
	footnote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(footnote)
	start_button.grab_focus()


func _start_new_match() -> void:
	if get_tree().paused:
		get_tree().paused = false
	_cleanup_game_nodes()
	_assign_controllers()
	menu_root.hide()
	game_running = true
	scores = [0, 0]
	current_round = 1
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_build_world()
	_build_split_screen()
	_start_round()


func _build_world() -> void:
	world_root = Node3D.new()
	world_root.name = "World"
	add_child(world_root)
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("09162c")
	sky_material.sky_horizon_color = Color("4b7085")
	sky_material.ground_bottom_color = Color("07101d")
	sky_material.ground_horizon_color = Color("32495a")
	sky_material.sun_angle_max = 18.0
	sky_material.sun_curve = 0.08
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.68
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.18
	environment.ssao_enabled = true
	environment.ssao_radius = 2.1
	environment.ssao_intensity = 2.15
	environment.glow_enabled = true
	environment.glow_intensity = 0.85
	world_environment.environment = environment
	world_root.add_child(world_environment)

	var sunlight := DirectionalLight3D.new()
	sunlight.rotation_degrees = Vector3(-52.0, -28.0, 0.0)
	sunlight.light_color = Color("fff1d0")
	sunlight.light_energy = 1.45
	sunlight.shadow_enabled = true
	sunlight.directional_shadow_max_distance = 80.0
	sunlight.directional_shadow_fade_start = 0.82
	world_root.add_child(sunlight)

	var fill := OmniLight3D.new()
	fill.position = Vector3(0.0, 9.0, 0.0)
	fill.omni_range = 42.0
	fill.light_energy = 4.2
	fill.light_color = Color("64c9ff")
	fill.shadow_enabled = false
	world_root.add_child(fill)

	arena = ArenaScript.new()
	arena.name = "ProceduralArena"
	world_root.add_child(arena)


func _build_split_screen() -> void:
	split_root = HBoxContainer.new()
	split_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	split_root.add_theme_constant_override("separation", 4)
	add_child(split_root)
	viewports.clear()
	cameras.clear()
	listeners.clear()
	viewmodels.clear()
	viewmodel_magazines.clear()
	viewmodel_knives.clear()
	muzzle_lights.clear()
	huds.clear()
	muzzle_times = [0.0, 0.0]
	viewmodel_kicks = [0.0, 0.0]
	knife_times = [0.0, 0.0]

	for index in 2:
		var container := SubViewportContainer.new()
		container.stretch = true
		container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		container.size_flags_stretch_ratio = 1.0
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		split_root.add_child(container)
		var viewport := SubViewport.new()
		viewport.name = "Player%dViewport" % (index + 1)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		viewport.msaa_3d = Viewport.MSAA_4X
		viewport.use_taa = true
		viewport.audio_listener_enable_3d = true
		viewport.world_3d = get_viewport().world_3d
		container.add_child(viewport)
		viewports.append(viewport)

		var camera := Camera3D.new()
		camera.fov = 84.0
		camera.near = 0.045
		camera.far = 180.0
		camera.cull_mask = 0
		camera.set_cull_mask_value(1, true)
		camera.set_cull_mask_value(2 + index, true)
		camera.set_cull_mask_value(5 - index, true)
		viewport.add_child(camera)
		camera.make_current()
		cameras.append(camera)

		var listener := AudioListener3D.new()
		camera.add_child(listener)
		listener.make_current()
		listeners.append(listener)

		var model_data := _build_viewmodel(camera, index)
		viewmodels.append(model_data.root)
		viewmodel_magazines.append(model_data.magazine)
		viewmodel_knives.append(model_data.knife)
		muzzle_lights.append(model_data.light)
		huds.append(_build_hud(viewport, index))

	_build_pause_menu()
	_build_match_menu()


func _build_viewmodel(camera: Camera3D, index: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "Viewmodel"
	root.position = Vector3(0.34, -0.31, -0.76)
	camera.add_child(root)
	var metal := _material(Color("161b27"), 0.2, 0.82)
	var grip := _material(Color("262c3b"), 0.72, 0.24)
	var accent := _material(COLOR_CYAN if index == 0 else COLOR_CORAL, 0.38, 0.48)
	_add_viewmodel_box(root, Vector3(0.2, 0.22, 0.72), Vector3(0.0, 0.08, -0.05), metal, index)
	var magazine := _add_viewmodel_box(root, Vector3(0.17, 0.32, 0.22), Vector3(0.0, -0.16, 0.16), grip, index)
	_add_viewmodel_box(root, Vector3(0.12, 0.07, 0.38), Vector3(0.0, 0.205, -0.08), accent, index)
	_add_viewmodel_box(root, Vector3(0.26, 0.16, 0.32), Vector3(0.0, -0.3, 0.18), accent, index)
	_add_viewmodel_box(root, Vector3(0.22, 0.22, 0.42), Vector3(-0.22, -0.28, 0.25), accent, index)
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 0.1, -0.52)
	light.omni_range = 5.0
	light.light_energy = 7.5
	light.light_color = Color("ffd36a")
	light.shadow_enabled = false
	light.visible = false
	root.add_child(light)
	var knife := Node3D.new()
	knife.position = Vector3(-0.48, -0.18, -0.02)
	knife.rotation = Vector3(-0.5, 0.15, -1.15)
	knife.visible = false
	root.add_child(knife)
	_add_viewmodel_box(knife, Vector3(0.1, 0.13, 0.78), Vector3(0.0, 0.0, -0.12), metal, index)
	_add_viewmodel_box(knife, Vector3(0.22, 0.12, 0.2), Vector3(0.0, 0.0, 0.35), accent, index)
	_add_viewmodel_box(knife, Vector3(0.13, 0.18, 0.34), Vector3(0.0, -0.05, 0.55), grip, index)
	return {"root": root, "light": light, "magazine": magazine, "knife": knife}


func _build_hud(viewport: SubViewport, index: int) -> Dictionary:
	var canvas := CanvasLayer.new()
	viewport.add_child(canvas)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(root)

	var vignette := ColorRect.new()
	vignette.color = Color(COLOR_CYAN if index == 0 else COLOR_CORAL, 0.055)
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vignette)

	var score := _label("0  :  0", 34, COLOR_TEXT)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score.anchor_left = 0.5
	score.anchor_right = 0.5
	score.offset_left = -190
	score.offset_right = 190
	score.offset_top = 25
	score.offset_bottom = 80
	root.add_child(score)

	var round_info := _label("RUNDE 1  •  BEST OF 7", 17, Color("a8bed2"))
	round_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	round_info.anchor_left = 0.5
	round_info.anchor_right = 0.5
	round_info.offset_left = -230
	round_info.offset_right = 230
	round_info.offset_top = 78
	round_info.offset_bottom = 112
	root.add_child(round_info)

	var spawn_notice := _label("", 24, COLOR_GOLD)
	spawn_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spawn_notice.anchor_left = 0.5
	spawn_notice.anchor_right = 0.5
	spawn_notice.offset_left = -330
	spawn_notice.offset_right = 330
	spawn_notice.offset_top = 116
	spawn_notice.offset_bottom = 158
	spawn_notice.visible = false
	root.add_child(spawn_notice)

	var health := _label("LEBEN 100", 31, COLOR_TEXT)
	health.anchor_top = 1.0
	health.anchor_bottom = 1.0
	health.offset_left = 34
	health.offset_right = 340
	health.offset_top = -92
	health.offset_bottom = -34
	root.add_child(health)

	var ammo := _label("7 / 14", 36, COLOR_GOLD)
	ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo.anchor_left = 1.0
	ammo.anchor_right = 1.0
	ammo.anchor_top = 1.0
	ammo.anchor_bottom = 1.0
	ammo.offset_left = -350
	ammo.offset_right = -34
	ammo.offset_top = -96
	ammo.offset_bottom = -34
	root.add_child(ammo)

	var status := _label("BEREIT", 19, Color("a8bed2"))
	status.anchor_top = 1.0
	status.anchor_bottom = 1.0
	status.offset_left = 34
	status.offset_right = 500
	status.offset_top = -132
	status.offset_bottom = -98
	root.add_child(status)

	var powerup := _label("", 22, COLOR_GOLD)
	powerup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	powerup.anchor_left = 0.5
	powerup.anchor_right = 0.5
	powerup.anchor_top = 1.0
	powerup.anchor_bottom = 1.0
	powerup.offset_left = -260
	powerup.offset_right = 260
	powerup.offset_top = -115
	powerup.offset_bottom = -72
	root.add_child(powerup)

	var radar := FootstepRadar.new()
	radar.anchor_left = 0.5
	radar.anchor_right = 0.5
	radar.anchor_top = 1.0
	radar.anchor_bottom = 1.0
	radar.offset_left = -75
	radar.offset_right = 75
	radar.offset_top = -270
	radar.offset_bottom = -120
	root.add_child(radar)

	var crosshair := _label("+", 33, Color(1, 1, 1, 0.92))
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair.anchor_left = 0.5
	crosshair.anchor_right = 0.5
	crosshair.anchor_top = 0.5
	crosshair.anchor_bottom = 0.5
	crosshair.offset_left = -28
	crosshair.offset_right = 28
	crosshair.offset_top = -34
	crosshair.offset_bottom = 34
	root.add_child(crosshair)

	var hit := _label("X", 41, COLOR_GOLD)
	hit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hit.anchor_left = 0.5
	hit.anchor_right = 0.5
	hit.anchor_top = 0.5
	hit.anchor_bottom = 0.5
	hit.offset_left = -40
	hit.offset_right = 40
	hit.offset_top = -46
	hit.offset_bottom = 46
	hit.visible = false
	root.add_child(hit)

	var zone := _label("", 22, COLOR_GOLD)
	zone.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zone.anchor_left = 0.5
	zone.anchor_right = 0.5
	zone.anchor_top = 0.5
	zone.anchor_bottom = 0.5
	zone.offset_left = -180
	zone.offset_right = 180
	zone.offset_top = 50
	zone.offset_bottom = 90
	zone.visible = false
	root.add_child(zone)

	var overlay := ColorRect.new()
	overlay.color = Color(0.01, 0.018, 0.035, 0.79)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.visible = false
	root.add_child(overlay)
	var overlay_center := CenterContainer.new()
	overlay_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(overlay_center)
	var overlay_text := _label("3", 70, COLOR_TEXT)
	overlay_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	overlay_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	overlay_text.custom_minimum_size = Vector2(560, 360)
	overlay_center.add_child(overlay_text)

	return {
		"health": health, "ammo": ammo, "status": status, "score": score,
		"round": round_info, "hit": hit, "hit_time": 0.0, "zone": zone,
		"powerup": powerup, "radar": radar, "spawn_notice": spawn_notice,
		"overlay": overlay, "overlay_text": overlay_text,
	}


func _start_round() -> void:
	round_token += 1
	var token := round_token
	round_active = false
	for old_player in players:
		if is_instance_valid(old_player):
			old_player.free()
	players.clear()
	current_seed = int(Time.get_unix_time_from_system()) ^ (current_round * 104729) ^ Time.get_ticks_msec()
	arena.generate(current_seed)
	for index in 2:
		var player := PlayerScript.new() as VoxelPlayer
		world_root.add_child(player)
		player.setup(index, assigned_devices[index], arena.spawn_points[index], arena.spawn_yaws[index])
		player.health_changed.connect(_on_player_health.bind(index))
		player.ammo_changed.connect(_on_player_ammo.bind(index))
		player.fired.connect(_on_player_fired.bind(index))
		player.hit_confirmed.connect(_on_hit_confirmed.bind(index))
		player.melee_performed.connect(_on_melee_performed.bind(index))
		player.footstep_made.connect(_on_footstep_made)
		player.died.connect(_on_player_died)
		players.append(player)
	for index in 2:
		var hud := huds[index]
		hud.overlay.visible = true
		hud.overlay_text.text = "RUNDE %d\n3" % current_round
		hud.overlay_text.add_theme_color_override("font_color", COLOR_CYAN if index == 0 else COLOR_CORAL)
		hud.hit.visible = false
		hud.zone.visible = false
		hud.spawn_notice.visible = false
	_run_countdown(token)


func _run_countdown(token: int) -> void:
	for number in [3, 2, 1]:
		if token != round_token or not game_running:
			return
		for index in 2:
			huds[index].overlay_text.text = "RUNDE %d\n%d" % [current_round, number]
		await get_tree().create_timer(0.72, false).timeout
	if token != round_token or not game_running:
		return
	for index in 2:
		huds[index].overlay_text.text = "LOS!"
	await get_tree().create_timer(0.46, false).timeout
	if token != round_token or not game_running:
		return
	for index in 2:
		huds[index].overlay.visible = false
		players[index].control_enabled = true
	round_active = true
	_schedule_round_powerup(token)


func _schedule_round_powerup(token: int) -> void:
	await get_tree().create_timer(POWERUP_SPAWN_DELAY, false).timeout
	if token != round_token or not round_active or not game_running:
		return
	var type_name := PowerupPickup.MEGA_JUMP if absi(int(current_seed / 2)) % 2 == 0 else PowerupPickup.SPEED_BUFF
	arena.spawn_round_powerup(type_name, current_seed)
	var readable_name := "MEGA JUMP" if type_name == PowerupPickup.MEGA_JUMP else "SPEED BOOST"
	for index in 2:
		huds[index].spawn_notice.text = "POWER-UP ERSCHIENEN: %s" % readable_name
		huds[index].spawn_notice.visible = true
	await get_tree().create_timer(2.2, false).timeout
	if token != round_token:
		return
	for index in 2:
		huds[index].spawn_notice.visible = false


func _on_player_health(value: int, index: int) -> void:
	if index < huds.size():
		huds[index].health.text = "LEBEN %d" % value
		huds[index].health.add_theme_color_override("font_color", COLOR_CORAL if value <= 35 else COLOR_TEXT)


func _on_player_ammo(magazine: int, reserve: int, is_reloading: bool, index: int) -> void:
	if index >= huds.size():
		return
	huds[index].ammo.text = "NACHLADEN …" if is_reloading else "%d / %d" % [magazine, reserve]


func _on_player_fired(_shooter: VoxelPlayer, start: Vector3, end: Vector3, hit_something: bool, index: int) -> void:
	viewmodel_kicks[index] = 1.0
	muzzle_times[index] = 0.045
	muzzle_lights[index].visible = true
	_create_tracer(start, end)
	if hit_something:
		_create_impact(end)


func _on_hit_confirmed(zone_name: String, lethal: bool, index: int) -> void:
	var hud := huds[index]
	hud.hit.visible = true
	hud.hit_time = 0.22
	hud.hit.text = "X"
	hud.hit.add_theme_color_override("font_color", COLOR_CORAL if lethal else COLOR_GOLD)
	hud.zone.text = ("ELIMINIERT • " if lethal else "TREFFER • ") + zone_name
	hud.zone.visible = true


func _on_melee_performed(_attacker: VoxelPlayer, _hit_target: bool, index: int) -> void:
	knife_times[index] = 0.52
	viewmodel_kicks[index] = 0.55


func _on_footstep_made(source: VoxelPlayer, loudness: float, hearing_distance: float) -> void:
	if players.size() != 2 or not round_active:
		return
	var listener_index := 1 - source.player_index
	var listener_player := players[listener_index]
	var offset := source.global_position - listener_player.global_position
	var distance := offset.length()
	if distance > hearing_distance:
		return
	var flat_direction := Vector3(offset.x, 0.0, offset.z).normalized()
	var forward := listener_player.get_aim_direction()
	forward.y = 0.0
	forward = forward.normalized()
	var right := Basis(Vector3.UP, listener_player.yaw).x.normalized()
	var bearing := atan2(flat_direction.dot(right), flat_direction.dot(forward))
	var strength := loudness * clampf(1.0 - distance / hearing_distance, 0.18, 1.0)
	var height_difference := clampf(offset.y / 4.0, -1.0, 1.0)
	(huds[listener_index].radar as FootstepRadar).pulse(bearing, strength, height_difference)


func _on_player_died(victim: VoxelPlayer, killer: VoxelPlayer, hit_zone: String) -> void:
	if not round_active:
		return
	round_active = false
	for player in players:
		player.control_enabled = false
	var winner_index := killer.player_index if killer != null else 1 - victim.player_index
	var loser_index := victim.player_index
	scores[winner_index] += 1
	for index in 2:
		var hud := huds[index]
		hud.overlay.visible = true
		if index == winner_index:
			hud.overlay_text.text = "DU BIST DER SCHÖNSTE\n\nRUNDE GEWONNEN"
			hud.overlay_text.add_theme_color_override("font_color", COLOR_GOLD)
		else:
			hud.overlay_text.text = "DU BIST VERDAMMTER EIN LOSER –\nSCHÄM DICH\n\n%s" % hit_zone
			hud.overlay_text.add_theme_color_override("font_color", COLOR_CORAL)
	var token := round_token
	await get_tree().create_timer(3.3, false).timeout
	if token != round_token or not game_running:
		return
	if scores[winner_index] >= 4:
		_show_match_result(winner_index)
	else:
		current_round += 1
		_start_round()


func _show_match_result(winner_index: int) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	match_root.visible = true
	var title := match_root.get_node("Center/Panel/Margin/Column/Title") as Label
	title.text = "SPIELER %d GEWINNT\n%d : %d" % [winner_index + 1, scores[winner_index], scores[1 - winner_index]]
	var subtitle := match_root.get_node("Center/Panel/Margin/Column/Subtitle") as Label
	subtitle.text = "DU BIST DER SCHÖNSTE" if winner_index == 0 else "DU BIST DER SCHÖNSTE"
	var rematch := match_root.get_node("Center/Panel/Margin/Column/Rematch") as Button
	rematch.grab_focus()


func _sync_cameras() -> void:
	if players.size() != 2:
		return
	for index in 2:
		if is_instance_valid(players[index]):
			cameras[index].global_transform = players[index].get_view_transform()


func _animate_viewmodels(delta: float) -> void:
	for index in 2:
		viewmodel_kicks[index] = move_toward(viewmodel_kicks[index], 0.0, delta * 7.8)
		var kick: float = viewmodel_kicks[index]
		var root := viewmodels[index]
		var reload_progress := players[index].get_reload_progress() if index < players.size() else 0.0
		var reload_arc := sin(reload_progress * PI)
		root.position = Vector3(0.34, -0.31 - kick * 0.035 - reload_arc * 0.11, -0.76 + kick * 0.11)
		root.rotation.x = kick * 0.18 + reload_arc * 0.32
		root.rotation.z = reload_arc * (-0.58 if index == 0 else 0.58)
		var magazine_drop := 0.0
		if reload_progress > 0.0:
			magazine_drop = -0.4 * (reload_progress * 2.0 if reload_progress < 0.5 else (1.0 - reload_progress) * 2.0)
		viewmodel_magazines[index].position = Vector3(0.0, -0.16 + magazine_drop, 0.16)
		knife_times[index] = maxf(0.0, knife_times[index] - delta)
		var knife := viewmodel_knives[index]
		knife.visible = knife_times[index] > 0.0
		if knife.visible:
			var knife_phase: float = 1.0 - float(knife_times[index]) / 0.52
			knife.rotation.z = -1.15 + sin(knife_phase * PI) * 1.8
			knife.position.y = -0.18 + sin(knife_phase * PI) * 0.12
		muzzle_times[index] -= delta
		if muzzle_times[index] <= 0.0:
			muzzle_lights[index].visible = false
		var hud := huds[index]
		if hud.hit_time > 0.0:
			hud.hit_time -= delta
			if hud.hit_time <= 0.0:
				hud.hit.visible = false
				hud.zone.visible = false


func _update_live_hud() -> void:
	for index in mini(2, players.size()):
		var player := players[index]
		var hud := huds[index]
		hud.score.text = "P1  %d   :   %d  P2" % scores
		hud.round.text = "RUNDE %d  •  SEED %06d" % [current_round, abs(current_seed) % 1000000]
		if player.crouching:
			hud.status.text = "GEDUCKT  •  LAUTLOS"
			hud.status.add_theme_color_override("font_color", COLOR_CYAN)
		elif player.sprinting:
			hud.status.text = "SPRINT  •  LAUTE SCHRITTE"
			hud.status.add_theme_color_override("font_color", COLOR_CORAL)
		else:
			hud.status.text = "BEWEGUNG  •  HÖRBARE SCHRITTE"
			hud.status.add_theme_color_override("font_color", Color("a8bed2"))
		var active_powerups: Array[String] = []
		if player.speed_buff_left > 0.0:
			active_powerups.append("SPEED %.1fs" % player.speed_buff_left)
		if player.mega_jump_left > 0.0:
			active_powerups.append("MEGA JUMP %.1fs" % player.mega_jump_left)
		hud.powerup.text = "  •  ".join(active_powerups)


func _create_tracer(start: Vector3, end: Vector3) -> void:
	var distance := start.distance_to(end)
	if distance < 0.02:
		return
	var tracer := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.013
	mesh.bottom_radius = 0.013
	mesh.height = distance
	mesh.radial_segments = 5
	tracer.mesh = mesh
	tracer.position = (start + end) * 0.5
	tracer.basis = Basis(Quaternion(Vector3.UP, (end - start).normalized()))
	tracer.material_override = _material(Color("ffd764"), 0.15, 0.0, true)
	world_root.add_child(tracer)
	_expire_node(tracer, 0.055)


func _create_impact(at: Vector3) -> void:
	var spark := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.1
	spark.mesh = mesh
	spark.position = at
	spark.material_override = _material(Color("ff9e45"), 0.2, 0.0, true)
	world_root.add_child(spark)
	_expire_node(spark, 0.12)


func _expire_node(node: Node, seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
	if is_instance_valid(node):
		node.queue_free()


func _build_pause_menu() -> void:
	pause_root = ColorRect.new()
	pause_root.name = "Pause"
	pause_root.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_root.color = Color(0.01, 0.018, 0.035, 0.86)
	pause_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_root.visible = false
	add_child(pause_root)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_root.add_child(center)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(560, 0)
	column.add_theme_constant_override("separation", 18)
	center.add_child(column)
	var title := _label("PAUSE", 64, COLOR_TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var resume := _button("WEITERSPIELEN", COLOR_CYAN)
	resume.pressed.connect(_toggle_pause)
	column.add_child(resume)
	var menu := _button("ZUM HAUPTMENÜ", COLOR_CORAL)
	menu.pressed.connect(_return_to_menu)
	column.add_child(menu)
	resume.focus_neighbor_bottom = menu.get_path()
	resume.grab_focus()


func _build_match_menu() -> void:
	match_root = ColorRect.new()
	match_root.name = "MatchResult"
	match_root.process_mode = Node.PROCESS_MODE_ALWAYS
	match_root.color = Color(0.01, 0.018, 0.035, 0.88)
	match_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	match_root.visible = false
	add_child(match_root)
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	match_root.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(720, 540)
	panel.add_theme_stylebox_override("panel", _panel_style(COLOR_PANEL, COLOR_GOLD, 4, 22))
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.name = "Margin"
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 48)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 20)
	margin.add_child(column)
	var title := _label("MATCH BEENDET", 54, COLOR_TEXT)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var subtitle := _label("DU BIST DER SCHÖNSTE", 28, COLOR_GOLD)
	subtitle.name = "Subtitle"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)
	var rematch := _button("REMATCH", COLOR_CYAN)
	rematch.name = "Rematch"
	rematch.pressed.connect(_start_new_match)
	column.add_child(rematch)
	var menu := _button("ZUM HAUPTMENÜ", COLOR_CORAL)
	menu.pressed.connect(_return_to_menu)
	column.add_child(menu)


func _toggle_pause() -> void:
	if not game_running or pause_root == null:
		return
	var pausing := not get_tree().paused
	get_tree().paused = pausing
	pause_root.visible = pausing
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if pausing else Input.MOUSE_MODE_CAPTURED
	if pausing:
		var resume := pause_root.get_node("CenterContainer/VBoxContainer/Button") if pause_root.has_node("CenterContainer/VBoxContainer/Button") else null
		if resume is Button:
			resume.grab_focus()


func _return_to_menu() -> void:
	get_tree().paused = false
	round_token += 1
	round_active = false
	game_running = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_cleanup_game_nodes()
	menu_root.show()
	_assign_controllers()
	start_button.grab_focus()


func _cleanup_game_nodes() -> void:
	for node in [pause_root, match_root, split_root, world_root]:
		if is_instance_valid(node):
			node.free()
	pause_root = null
	match_root = null
	split_root = null
	world_root = null
	arena = null
	players.clear()
	viewports.clear()
	cameras.clear()
	listeners.clear()
	viewmodels.clear()
	viewmodel_magazines.clear()
	viewmodel_knives.clear()
	muzzle_lights.clear()
	huds.clear()


func _assign_controllers() -> void:
	var devices := Input.get_connected_joypads()
	devices.sort()
	assigned_devices = [-1, -1]
	for index in mini(2, devices.size()):
		assigned_devices[index] = devices[index]
	if players.size() == 2:
		for index in 2:
			players[index].controller_device = assigned_devices[index]
	if controller_label == null:
		return
	var lines: Array[String] = []
	for index in 2:
		var device: int = assigned_devices[index]
		if device >= 0:
			lines.append("SPIELER %d  ✓  %s" % [index + 1, Input.get_joy_name(device)])
		else:
			lines.append("SPIELER %d  •  Tastatur%s" % [index + 1, "/Maus" if index == 0 else "-Fallback"])
	controller_label.text = "\n".join(lines)
	controller_label.add_theme_color_override("font_color", COLOR_CYAN if devices.size() >= 2 else COLOR_GOLD)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	call_deferred("_assign_controllers")


func _label(text_value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0.01, 0.02, 0.04, 0.8))
	return label


func _button(text_value: String, accent: Color) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(0, 72)
	button.add_theme_font_size_override("font_size", 24)
	button.add_theme_color_override("font_color", COLOR_TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_focus_color", Color.WHITE)
	button.add_theme_stylebox_override("normal", _panel_style(Color(accent, 0.16), Color(accent, 0.55), 2, 10))
	button.add_theme_stylebox_override("hover", _panel_style(Color(accent, 0.28), accent, 3, 10))
	button.add_theme_stylebox_override("focus", _panel_style(Color(accent, 0.32), accent, 4, 10))
	button.add_theme_stylebox_override("pressed", _panel_style(Color(accent, 0.4), Color.WHITE, 3, 10))
	return button


func _panel_style(fill: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	return style


func _material(color: Color, roughness: float, metallic: float, emission := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	if emission:
		material.emission_enabled = true
		material.emission = color * 1.4
		material.emission_energy_multiplier = 2.4
	return material


func _add_viewmodel_box(parent: Node3D, size: Vector3, at: Vector3, material: Material, player_index: int) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.position = at
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_instance.set_layer_mask_value(1, false)
	mesh_instance.set_layer_mask_value(2 + player_index, true)
	parent.add_child(mesh_instance)
	return mesh_instance


func _start_music() -> void:
	music_player = AudioStreamPlayer.new()
	music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	music_player.stream = AudioFactory.background_music()
	music_player.volume_db = -17.0
	add_child(music_player)
	music_player.play()
