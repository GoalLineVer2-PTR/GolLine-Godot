extends Node3D

const StadiumBuilderScript = preload("res://scripts/StadiumBuilder.gd")
const GoalkeeperControllerScript = preload("res://scripts/GoalkeeperController.gd")
const KickerControllerScript = preload("res://scripts/KickerController.gd")
const GoalDetectorScript = preload("res://scripts/GoalDetector.gd")
const VarStreamClientScript = preload("res://scripts/VarStreamClient.gd")
const TeamCatalogScript = preload("res://scripts/TeamCatalog.gd")
const RefereeWatchScript = preload("res://scripts/RefereeWatchUI.gd")

const GOAL_HALF_WIDTH: float = 3.66
const GOAL_HEIGHT: float = 2.44
const GOAL_DEPTH: float = 1.90
const POST_RADIUS: float = 0.06
const BALL_RADIUS: float = 0.11
const GOAL_LINE_Z: float = 0.0
const PENALTY_SPOT_Z: float = 11.0
const MAX_AIM_X_NORM: float = 1.45
const MAX_AIM_Y_NORM: float = 1.45
const MAGNUS_COEFF: float = 0.08
const MAX_SPIN_Y: float = 28.0

var stadium: Node3D
var goalkeeper: Node3D
var kicker: Node3D
var goal_detector: Node
var var_stream: Node
var ball_mesh: MeshInstance3D
var _last_history_shots: Array = []

# Equipos y Marcador
var teams: Array[Dictionary] = []
var kicker_team_idx: int = 2 # Argentina por defecto
var gk_team_idx: int = 3     # Brasil por defecto
var score_goals: int = 0
var score_saves: int = 0

# Cámaras
var cameras: Dictionary = {}
var active_cam_key: String = "main"
var orbit_theta: float = 0.35
var orbit_phi: float = 1.15
var orbit_radius: float = 8.5
var orbit_dragging: bool = false

# Estado de la simulación ("menu", "live", "runup", "shooting", "replay")
var mode: String = "menu"
var pending_shot_cfg: Dictionary = {}
var ball_pos: Vector3 = Vector3(0.0, BALL_RADIUS, PENALTY_SPOT_Z)
var ball_vel: Vector3 = Vector3.ZERO
var ball_spin_y: float = 0.0
var ball_in_flight: bool = false
var flight_time: float = 0.0
var max_penetration_pct: float = 0.0
var goal_declared: bool = false
var hit_goalpost: bool = false
var saved_by_keeper: bool = false
var var_nogol_sent: bool = false
var outcome_detail: String = "ESPERANDO DISPARO"

# Parámetros de disparo y métodos de control
var control_mode: String = "mouse_arrow" # "mouse_arrow" o "two_bars"
var shot_x: float = 0.0
var shot_y: float = 0.45
var shot_power: float = 0.78
var shot_curve: float = 0.0

var mouse_charging: bool = false
var mouse_charge_dir: float = 1.0
var mouse_charge_start_y: float = 0.0

var osc_active: bool = false
var osc_phase: int = 0
var osc_dir: float = 1.0
var osc_speed: float = 1.75

# Replay VAR 60 FPS
var replay_frames: Array[Dictionary] = []
var critical_frame_idx: int = 0
var replay_playing: bool = false
var replay_index: float = 0.0
var replay_speed: float = 0.25
var auto_replay: bool = false
var show_laser: bool = true
var show_hawkeye: bool = true

var match_seconds: float = 2700.0
var clock_paused: bool = false
var sim_time: float = 0.0

# Nodos de UI Broadcast Minimalista
var menu_overlay: Control
var hud_root: Control
var drawer_panel: PanelContainer
var replay_panel: PanelContainer
var referee_watch: Control
var lbl_scoreboard: Label
var lbl_mode_chip: Label
var lbl_var_link: Label
var lbl_banner: Label

var bar_h_panel: PanelContainer
var bar_v_panel: PanelContainer
var bar_h_marker: ColorRect
var bar_v_marker: ColorRect
var lbl_bar_h_status: Label
var lbl_bar_v_status: Label
const BAR_H_WIDTH: float = 360.0
const BAR_V_HEIGHT: float = 200.0

var opt_control_mode: OptionButton
var opt_difficulty: OptionButton
var opt_menu_kicker: OptionButton
var opt_menu_gk: OptionButton
var opt_menu_diff: OptionButton
var opt_menu_ctrl: OptionButton
var slider_x: HSlider
var slider_y: HSlider
var slider_power: HSlider
var slider_curve: HSlider
var btn_osc: Button
var lbl_ai_stats: Label
var slider_replay: HSlider
var lbl_replay_time: Label
var btn_replay_play: Button
var chk_auto_replay: CheckButton
var vbox_history: VBoxContainer
var lbl_kpi_shots: Label
var lbl_kpi_goals: Label
var lbl_kpi_lat: Label

func _ready() -> void:
	teams = TeamCatalogScript.get_teams()
	_setup_environment_and_lights()

	stadium = StadiumBuilderScript.new()
	add_child(stadium)
	stadium.build_complete_stadium()

	goalkeeper = GoalkeeperControllerScript.new()
	add_child(goalkeeper)
	goalkeeper.build_articulated_goalkeeper()

	kicker = KickerControllerScript.new()
	add_child(kicker)
	kicker.build_kicker()

	_build_soccer_ball()
	_build_cameras()
	_build_clean_hud_and_start_menu()

	goal_detector = GoalDetectorScript.new()
	add_child(goal_detector)
	goal_detector.history_loaded.connect(_on_history_loaded)
	goal_detector.fetch_historial_mongodb()

	var_stream = VarStreamClientScript.new()
	add_child(var_stream)
	var_stream.connection_state_changed.connect(_on_var_stream_state_changed)
	var_stream.setup(self, goal_detector.get_ws_url("/ws/godot"))

	_apply_selected_teams()
	_show_start_menu()

func _setup_environment_and_lights() -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#060c1c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#334155")
	env.ambient_light_energy = 1.45
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.38

	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.position = Vector3(14.0, 26.0, 18.0)
	sun.look_at_from_position(sun.position, Vector3.ZERO, Vector3.UP)
	sun.light_energy = 1.65
	sun.light_color = Color("#fffbeb")
	sun.shadow_enabled = true
	add_child(sun)

	# Luz de relleno suave desde el frente del campo para dar volumen a jugadores y pelota
	var fill_light: DirectionalLight3D = DirectionalLight3D.new()
	fill_light.position = Vector3(-12.0, 16.0, -14.0)
	fill_light.look_at_from_position(fill_light.position, Vector3(0.0, 1.0, 6.0), Vector3.UP)
	fill_light.light_energy = 0.55
	fill_light.light_color = Color("#bae6fd")
	fill_light.shadow_enabled = false
	add_child(fill_light)

func _build_soccer_ball() -> void:
	ball_mesh = MeshInstance3D.new()
	var sph: SphereMesh = SphereMesh.new()
	sph.radius = BALL_RADIUS
	sph.height = BALL_RADIUS * 2.0
	sph.radial_segments = 48
	sph.rings = 24
	ball_mesh.mesh = sph

	var bmat: StandardMaterial3D = StandardMaterial3D.new()
	bmat.albedo_color = Color("#ffffff")
	bmat.albedo_texture = _generate_fifa_ball_texture()
	bmat.roughness = 0.24
	bmat.metallic = 0.04
	bmat.clearcoat_enabled = true
	bmat.clearcoat = 0.45
	bmat.clearcoat_roughness = 0.18
	ball_mesh.material_override = bmat
	ball_mesh.position = ball_pos
	add_child(ball_mesh)

func _generate_fifa_ball_texture() -> ImageTexture:
	# Textura equirectangular 512x256 con los 12 pentágonos del icosaedro sobre cuero blanco perlado
	var w: int = 512
	var h: int = 256
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGB8)

	var phi: float = (1.0 + sqrt(5.0)) * 0.5
	var raw_verts: Array[Vector3] = [
		Vector3(0, 1, phi), Vector3(0, -1, phi), Vector3(0, 1, -phi), Vector3(0, -1, -phi),
		Vector3(1, phi, 0), Vector3(-1, phi, 0), Vector3(1, -phi, 0), Vector3(-1, -phi, 0),
		Vector3(phi, 0, 1), Vector3(-phi, 0, 1), Vector3(phi, 0, -1), Vector3(-phi, 0, -1)
	]
	var pent_centers: Array[Vector3] = []
	for v in raw_verts:
		pent_centers.append(v.normalized())

	var col_white := Color("#f8fafc")
	var col_cream := Color("#e2e8f0")
	var col_black := Color("#111827")
	var col_seam := Color("#94a3b8")
	var col_accent := Color("#0284c7")

	for y in range(h):
		var v_norm: float = (float(y) + 0.5) / float(h)
		var theta: float = v_norm * PI
		var sin_t: float = sin(theta)
		var cos_t: float = cos(theta)
		for x in range(w):
			var u_norm: float = (float(x) + 0.5) / float(w)
			var lon: float = u_norm * TAU
			var p := Vector3(sin_t * cos(lon), cos_t, sin_t * sin(lon))

			var d1: float = -2.0
			var d2: float = -2.0
			for c in pent_centers:
				var d: float = p.dot(c)
				if d > d1:
					d2 = d1
					d1 = d
				elif d > d2:
					d2 = d

			var col: Color = col_white
			if d1 > 0.915:
				col = col_black
			elif d1 > 0.896:
				col = col_accent
			elif (d1 - d2) < 0.022:
				col = col_seam
			elif d1 < 0.84:
				col = col_cream
			img.set_pixel(x, y, col)

	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _build_cameras() -> void:
	# Cámara Ejecutor detrás y ligeramente sobre el hombro del pateador para ver al jugador y el 100% del arco despejado
	var cam_configs: Dictionary = {
		"main": {"pos": Vector3(0.45, 2.25, 16.8), "look": Vector3(0.0, 1.15, 0.0)},
		"varLeft": {"pos": Vector3(-5.5, 0.95, 0.0), "look": Vector3(0.0, 0.95, 0.0)},
		"varRight": {"pos": Vector3(5.5, 0.95, 0.0), "look": Vector3(0.0, 0.95, 0.0)},
		"topDown": {"pos": Vector3(0.0, 8.2, 0.0), "look": Vector3(0.0, 0.0, 0.01)},
		"behindNet": {"pos": Vector3(0.0, 1.85, -3.5), "look": Vector3(0.0, 1.0, 6.0)},
		"gkPov": {"pos": Vector3(0.0, 1.75, 0.35), "look": Vector3(0.0, 0.6, 11.0)},
		"freeOrbit": {"pos": Vector3(4.2, 2.8, 5.8), "look": Vector3(0.0, 1.0, 0.0)}
	}
	for k in cam_configs.keys():
		var ks: String = str(k)
		var cfg: Dictionary = cam_configs[ks]
		var c: Camera3D = Camera3D.new()
		c.fov = 48.0 if ks != "topDown" else 38.0
		add_child(c)
		c.look_at_from_position(cfg["pos"], cfg["look"], Vector3.UP)
		cameras[ks] = c
	set_camera_mode("main")

func set_camera_mode(cam_key: String) -> void:
	if not cameras.has(cam_key):
		return
	active_cam_key = cam_key
	var cam: Camera3D = cameras[cam_key]
	cam.make_current()
	_update_scoreboard_text()

func _apply_selected_teams() -> void:
	var kt: Dictionary = teams[kicker_team_idx]
	var gt: Dictionary = teams[gk_team_idx]
	kicker.apply_team_kit(kt)
	goalkeeper.apply_team_kit(gt)
	stadium.update_jumbotron("idle", "%s vs %s • LA BOMBONERA" % [str(kt["short"]), str(gt["short"])])
	_update_scoreboard_text()

func _update_scoreboard_text() -> void:
	if not lbl_scoreboard:
		return
	var kt: Dictionary = teams[kicker_team_idx]
	var gt: Dictionary = teams[gk_team_idx]
	var mins: int = int(match_seconds / 60.0)
	var secs: int = int(match_seconds) % 60
	var cam_short: Dictionary = {
		"main": "CAM 1", "varLeft": "VAR IZQ", "varRight": "VAR DER",
		"topDown": "HAWK-EYE", "behindNet": "RED", "gkPov": "POV ARQ", "freeOrbit": "DRONE"
	}
	var cur_pct: float = GoalDetectorScript.compute_goal_line_penetration_pct(ball_pos)
	lbl_scoreboard.text = "  ⚽ %s %d - %d %s   |   %02d:%02d   |   %s   |   GLT: %.0f%%  " % [
		str(kt["short"]), score_goals, score_saves, str(gt["short"]),
		mins, secs, str(cam_short.get(active_cam_key, "CAM 1")), cur_pct
	]

func _show_start_menu() -> void:
	mode = "menu"
	mouse_charging = false
	osc_active = false
	if menu_overlay: menu_overlay.visible = true
	if hud_root: hud_root.visible = false
	if stadium.aim_reticle: stadium.aim_reticle.visible = false
	stadium.update_charge_arrow_3d(false, ball_pos, 0, 0, 0, 0)
	set_camera_mode("freeOrbit")

func _start_match_from_menu() -> void:
	kicker_team_idx = opt_menu_kicker.selected
	gk_team_idx = opt_menu_gk.selected
	var diff_keys: Array[String] = ["rookie", "normal", "pro", "elite", "line_drama", "off"]
	goalkeeper.difficulty = diff_keys[opt_menu_diff.selected]
	if opt_difficulty: opt_difficulty.selected = opt_menu_diff.selected
	control_mode = "mouse_arrow" if opt_menu_ctrl.selected == 0 else "two_bars"

	score_goals = 0
	score_saves = 0
	_apply_selected_teams()

	if menu_overlay: menu_overlay.visible = false
	if hud_root: hud_root.visible = true
	if drawer_panel: drawer_panel.visible = false
	set_camera_mode("main")
	_reset_to_ready_position()
	set_control_mode(control_mode)

func set_control_mode(new_mode: String) -> void:
	control_mode = new_mode
	mouse_charging = false
	osc_active = false
	stadium.update_charge_arrow_3d(false, ball_pos, 0, 0, 0, 0)
	var is_bars: bool = (control_mode == "two_bars")
	if bar_h_panel: bar_h_panel.visible = is_bars and mode == "live"
	if bar_v_panel: bar_v_panel.visible = is_bars and mode == "live"
	if opt_control_mode: opt_control_mode.selected = 1 if is_bars else 0
	if btn_osc:
		btn_osc.visible = is_bars
		btn_osc.text = "🎯 Iniciar 2 Barras (Espacio)"
	if lbl_mode_chip:
		lbl_mode_chip.text = "🎮 MODO 2 BARRAS [ESPACIO]" if is_bars else "🖱️ MODO MOUSE: Mantené Clic Izq en el Arco (Subí/Bajá = Carambola)"
		lbl_mode_chip.modulate = Color("#4ade80") if is_bars else Color("#38bdf8")

func _process(dt: float) -> void:
	sim_time += dt

	# Cámara panorámica giratoria sobre La Bombonera durante el Menú de Inicio
	if mode == "menu":
		orbit_theta += dt * 0.22
		var ox: float = 14.5 * sin(orbit_theta)
		var oz: float = 14.5 * cos(orbit_theta)
		var cam_orb: Camera3D = cameras["freeOrbit"]
		cam_orb.look_at_from_position(Vector3(ox, 4.6, oz + 3.0), Vector3(0, 1.2, 3.0), Vector3.UP)
		goalkeeper.anim_time += dt
		goalkeeper.apply_animation_pose("IdleAlert", goalkeeper.anim_time, goalkeeper.gk_pos, ball_pos, false, true)
		kicker.update_kicker(dt)
		stadium.update_stadium_dynamics(dt, sim_time, ball_pos, 0.0, false, false)
		return

	if not clock_paused:
		match_seconds += dt
	_update_scoreboard_text()

	if mode == "live":
		kicker.update_kicker(dt)
		if mouse_charging:
			shot_power += 1.38 * mouse_charge_dir * dt
			if shot_power >= 1.0: shot_power = 1.0; mouse_charge_dir = -1.0
			elif shot_power <= 0.18: shot_power = 0.18; mouse_charge_dir = 1.0
			if slider_power: slider_power.set_value_no_signal(shot_power)
			if lbl_mode_chip:
				var curve_pct: int = int(round(shot_curve * 100.0))
				var curve_dir: String = "RECTO"
				if curve_pct > 6: curve_dir = "COMBA DER ↷"
				elif curve_pct < -6: curve_dir = "COMBA IZQ ↶"
				lbl_mode_chip.text = "⚡ POTENCIA: %d%%   |   🌀 EFECTO: %+d%% (%s)" % [int(round(shot_power * 100.0)), curve_pct, curve_dir]
				lbl_mode_chip.modulate = Color("#facc15") if absf(shot_curve) > 0.12 else Color("#38bdf8")
			stadium.update_charge_arrow_3d(true, ball_pos, shot_x * GOAL_HALF_WIDTH, maxf(BALL_RADIUS, shot_y * GOAL_HEIGHT), shot_power, shot_curve)

		if osc_active:
			_update_two_bar_oscillator(dt)
		_update_graphic_bars_ui()

		goalkeeper.anim_time += dt
		if goalkeeper.current_anim == "IdleAlert" or goalkeeper.current_anim == "SideStep":
			if goalkeeper.current_anim == "SideStep":
				goalkeeper.gk_pos.x = sin(goalkeeper.anim_time * 2.4) * 1.45
			goalkeeper.apply_animation_pose(goalkeeper.current_anim, goalkeeper.anim_time, goalkeeper.gk_pos, ball_pos, false, true)
		else:
			var cycle_dur: float = 1.65
			var norm_dive: float = fmod(goalkeeper.anim_time, cycle_dur) / cycle_dur
			var reach_move: float = minf(1.0, norm_dive / 0.44)
			var ease: float = 1.0 - pow(1.0 - reach_move, 2.2)
			var rec_back: float = ((norm_dive - 0.76) / 0.24) * 0.35 if norm_dive > 0.76 else 0.0
			goalkeeper.gk_pos.x = lerpf(0.0, goalkeeper.target_x, ease * (1.0 - rec_back))
			goalkeeper.apply_animation_pose(goalkeeper.current_anim, norm_dive, goalkeeper.gk_pos, ball_pos, false, false)

		if stadium.aim_reticle:
			stadium.aim_reticle.visible = true
			stadium.aim_reticle.position = Vector3(shot_x * GOAL_HALF_WIDTH, maxf(0.15, shot_y * GOAL_HEIGHT), GOAL_LINE_Z + 0.03)
			var is_out: bool = absf(shot_x) > 1.0 or shot_y > 1.0
			if stadium.aim_reticle_mat:
				var rcol: Color = Color("#ef4444") if is_out else Color("#10b981")
				stadium.aim_reticle_mat.albedo_color = rcol
				stadium.aim_reticle_mat.emission = rcol
		stadium.update_stadium_dynamics(dt, sim_time, ball_pos, 0.0, show_laser, show_hawkeye)

	elif mode == "runup":
		# Carrera de aproximación del Jugador Ejecutor 3D hasta el impacto exacto con el balón
		goalkeeper.anim_time += dt
		goalkeeper.apply_animation_pose("IdleAlert", goalkeeper.anim_time, goalkeeper.gk_pos, ball_pos, false, true)
		var hit_ball: bool = kicker.update_kicker(dt)
		if hit_ball:
			_launch_ball_physics(pending_shot_cfg)

	elif mode == "shooting":
		kicker.update_kicker(dt)

	elif mode == "replay":
		if stadium.aim_reticle: stadium.aim_reticle.visible = false
		if replay_playing and replay_frames.size() > 1:
			var max_idx: float = float(replay_frames.size() - 1)
			replay_index += dt * 60.0 * replay_speed
			if replay_index >= max_idx:
				replay_index = 0.0
			apply_replay_frame(replay_index)

	var stream_uses_pov: bool = var_stream != null and var_stream.has_method("is_using_camera") and bool(var_stream.call("is_using_camera", "gkPov"))
	var stream_uses_drone: bool = var_stream != null and var_stream.has_method("is_using_camera") and bool(var_stream.call("is_using_camera", "freeOrbit"))

	if (active_cam_key == "gkPov" or stream_uses_pov) and goalkeeper.head:
		var hpos: Vector3 = goalkeeper.head.global_position
		var cam_pov: Camera3D = cameras["gkPov"]
		cam_pov.look_at_from_position(hpos + Vector3(0, 0.06, 0.22), ball_pos, Vector3.UP)

	if active_cam_key == "freeOrbit" or stream_uses_drone:
		if stream_uses_drone and active_cam_key != "freeOrbit" and not orbit_dragging:
			orbit_theta += dt * 0.35
		var ox: float = orbit_radius * sin(orbit_phi) * sin(orbit_theta)
		var oy: float = maxf(0.3, orbit_radius * cos(orbit_phi))
		var oz: float = orbit_radius * sin(orbit_phi) * cos(orbit_theta)
		var cam_orb: Camera3D = cameras["freeOrbit"]
		cam_orb.look_at_from_position(Vector3(ox, oy, oz), Vector3(0, 1.0, 0), Vector3.UP)

func _physics_process(dt: float) -> void:
	if mode != "shooting" or not ball_in_flight:
		return

	flight_time += dt
	var gravity: float = 9.81

	ball_vel.y -= gravity * dt
	var magnus_accel_x: float = -ball_spin_y * ball_vel.z * MAGNUS_COEFF
	ball_vel.x += magnus_accel_x * dt
	ball_vel *= (1.0 - 0.08 * dt)
	ball_pos += ball_vel * dt

	ball_mesh.position = ball_pos
	ball_mesh.rotate_x(ball_vel.z * dt * 0.5)
	ball_mesh.rotate_y(ball_spin_y * dt * 1.15)

	var profile: Dictionary = GoalkeeperControllerScript.DIFFICULTY_PROFILES.get(goalkeeper.difficulty, GoalkeeperControllerScript.DIFFICULTY_PROFILES["normal"])
	var delay: float = goalkeeper.reaction_delay

	if goalkeeper.reacting and flight_time >= delay:
		goalkeeper.anim_time += dt
		var t_norm_raw: float = goalkeeper.anim_time / goalkeeper.anim_duration if goalkeeper.anim_duration > 0.0 else 0.0
		var move_prog: float = minf(1.0, t_norm_raw / 0.44)
		var ease_out: float = 1.0 - pow(1.0 - move_prog, 2.2)
		goalkeeper.gk_pos.x = lerpf(goalkeeper.dive_start_x, goalkeeper.target_x, ease_out)

		var track_rate: float = float(profile["live_track_rate"])
		if track_rate > 0.0 and not goalkeeper.guessed_wrong_side and ball_pos.z > goalkeeper.gk_pos.z - 0.15 and ball_vel.z < 0.0:
			var lead_glove: Node3D = goalkeeper.left_glove if ball_pos.x >= 0.0 else goalkeeper.right_glove
			if lead_glove:
				var err_gx: float = ball_pos.x - lead_glove.global_position.x
				goalkeeper.target_x = clampf(goalkeeper.target_x + err_gx * track_rate * dt, -GOAL_HALF_WIDTH + 0.35, GOAL_HALF_WIDTH - 0.35)
			goalkeeper.target_y = lerpf(goalkeeper.target_y, ball_pos.y, minf(1.0, track_rate * dt))

	var t_norm: float = (goalkeeper.anim_time / goalkeeper.anim_duration) if (goalkeeper.reacting and flight_time >= delay and goalkeeper.anim_duration > 0.0) else 0.0
	goalkeeper.apply_animation_pose("IdleAlert" if flight_time < delay else goalkeeper.current_anim, t_norm, goalkeeper.gk_pos, ball_pos, saved_by_keeper, false)

	if ball_pos.y < BALL_RADIUS:
		ball_pos.y = BALL_RADIUS
		if ball_vel.y < 0.0:
			ball_vel.y = -ball_vel.y * 0.58
			ball_vel.x *= 0.88
			ball_vel.z *= 0.84

	_check_goalpost_collisions()
	_check_goalkeeper_collision()
	_check_goal_net_containment()

	var inside_x: bool = ball_pos.x >= -(GOAL_HALF_WIDTH - BALL_RADIUS * 0.4) and ball_pos.x <= (GOAL_HALF_WIDTH - BALL_RADIUS * 0.4)
	var under_y: bool = ball_pos.y <= (GOAL_HEIGHT - BALL_RADIUS * 0.3)
	var pct: float = GoalDetectorScript.compute_goal_line_penetration_pct(ball_pos) if (inside_x and under_y) else 0.0
	if pct > max_penetration_pct:
		max_penetration_pct = pct

	if not goal_declared and GoalDetectorScript.is_full_goal_valid(ball_pos):
		goal_declared = true
		score_goals += 1
		max_penetration_pct = 100.0
		outcome_detail = "¡GOL VÁLIDO (100% CRUZÓ LA LÍNEA)!"
		var speed_kmh: float = ball_vel.length() * 3.6
		goal_detector.post_estado_var("gol")
		kicker.trigger_reaction(true)
		_show_banner("⚽ ¡GOL DE %s!  %.1f km/h • 100%%" % [str(teams[kicker_team_idx]["name"]).to_upper(), speed_kmh], Color("#4ade80"))
		if referee_watch: referee_watch.set_watch_state("gol", "%.0f KM/H • 100%%" % speed_kmh)
		clock_paused = true
		stadium.update_jumbotron("gol", "GOL %s • %.1f KM/H" % [str(teams[kicker_team_idx]["short"]), speed_kmh])

	if not goal_declared and not var_nogol_sent and ball_pos.z < -0.15:
		if not inside_x or not under_y:
			var_nogol_sent = true
			goal_detector.post_estado_var("nogol")

	if Engine.get_physics_frames() % 4 == 0:
		_record_replay_keyframe(pct)
		stadium.update_ball_trail_3d(replay_frames, replay_frames.size())
		stadium.update_stadium_dynamics(dt * 4.0, sim_time, ball_pos, pct, show_laser, show_hawkeye)

	var resolved_early: bool = (goal_declared or saved_by_keeper or var_nogol_sent) and flight_time >= 1.15
	if resolved_early or flight_time >= 2.15 or (flight_time > 0.85 and ball_vel.length() < 0.8):
		_finish_shot_turn()

func execute_shot(custom_cfg: Dictionary = {}) -> void:
	# Inicia primero la carrera del Jugador Ejecutor 3D; el balón sale en el instante exacto del impacto
	mode = "runup"
	pending_shot_cfg = custom_cfg
	osc_active = false
	mouse_charging = false
	if bar_h_panel: bar_h_panel.visible = false
	if bar_v_panel: bar_v_panel.visible = false
	if replay_panel: replay_panel.visible = false
	stadium.update_charge_arrow_3d(false, ball_pos, 0, 0, 0, 0)
	if stadium.aim_reticle: stadium.aim_reticle.visible = false
	kicker.start_runup()

func _launch_ball_physics(custom_cfg: Dictionary) -> void:
	mode = "shooting"
	var xn: float = float(custom_cfg.get("x", shot_x))
	var yn: float = float(custom_cfg.get("y", shot_y))
	var pn: float = float(custom_cfg.get("power", shot_power))
	var cn: float = float(custom_cfg.get("curve", shot_curve))

	var tx: float = xn * GOAL_HALF_WIDTH
	var ty: float = maxf(BALL_RADIUS, yn * GOAL_HEIGHT)

	ball_pos = Vector3(0.0, BALL_RADIUS, PENALTY_SPOT_Z)
	ball_mesh.position = ball_pos
	ball_in_flight = true
	flight_time = 0.0
	max_penetration_pct = 0.0
	goal_declared = false
	hit_goalpost = false
	saved_by_keeper = false
	var_nogol_sent = false
	outcome_detail = "EN VUELO..."

	var speed_mps: float = 13.5 + pn * 22.5
	var dist_z: float = PENALTY_SPOT_Z - GOAL_LINE_Z
	var est_time: float = dist_z / speed_mps
	var gravity: float = 9.81

	ball_spin_y = cn * MAX_SPIN_Y
	var magnus_accel_est: float = ball_spin_y * speed_mps * MAGNUS_COEFF
	var magnus_offset: float = 0.5 * magnus_accel_est * est_time * est_time
	var vx: float = (tx - magnus_offset) / est_time
	var vy: float = (ty - BALL_RADIUS + 0.5 * gravity * est_time * est_time) / est_time
	var vz: float = -speed_mps
	ball_vel = Vector3(vx, vy, vz)

	if custom_cfg.has("direct_velocity"):
		ball_vel = custom_cfg["direct_velocity"]
		ball_spin_y = float(custom_cfg.get("spin_y", 0.0))

	goalkeeper.gk_pos = Vector3(0.0, 0.0, -0.05 if goalkeeper.difficulty == "line_drama" else 0.25)
	goalkeeper.trigger_reaction(tx, ty, est_time, ball_spin_y)
	_update_gk_status_ui()

	replay_frames.clear()
	critical_frame_idx = 0
	_record_replay_keyframe(0.0)

	goal_detector.post_estado_var("idle")
	if referee_watch: referee_watch.set_watch_state("idle", "JUGADA EN CURSO")
	clock_paused = false
	stadium.update_jumbotron("idle", "REVISANDO JUGADA...")

func _check_goalpost_collisions() -> void:
	var post_z: float = GOAL_LINE_Z + POST_RADIUS
	var min_dist: float = BALL_RADIUS + POST_RADIUS
	var post_xs: Array[float] = [-GOAL_HALF_WIDTH, GOAL_HALF_WIDTH]
	if ball_pos.y <= GOAL_HEIGHT + BALL_RADIUS:
		for post_x in post_xs:
			var dx: float = ball_pos.x - post_x
			var dz: float = ball_pos.z - post_z
			var dist: float = sqrt(dx * dx + dz * dz)
			if dist < min_dist and dist > 0.0001:
				var nx: float = dx / dist
				var nz: float = dz / dist
				ball_pos.x = post_x + nx * min_dist
				ball_pos.z = post_z + nz * min_dist
				var dot_p: float = ball_vel.x * nx + ball_vel.z * nz
				if dot_p < 0.0:
					ball_vel.x -= 1.75 * dot_p * nx
					ball_vel.z -= 1.75 * dot_p * nz
					ball_vel *= 0.78
					hit_goalpost = true

	if absf(ball_pos.x) <= GOAL_HALF_WIDTH + BALL_RADIUS:
		var dy: float = ball_pos.y - GOAL_HEIGHT
		var dz: float = ball_pos.z - post_z
		var dist: float = sqrt(dy * dy + dz * dz)
		if dist < min_dist and dist > 0.0001:
			var ny: float = dy / dist
			var nz: float = dz / dist
			ball_pos.y = GOAL_HEIGHT + ny * min_dist
			ball_pos.z = post_z + nz * min_dist
			var dot_p: float = ball_vel.y * ny + ball_vel.z * nz
			if dot_p < 0.0:
				ball_vel.y -= 1.72 * dot_p * ny
				ball_vel.z -= 1.72 * dot_p * nz
				ball_vel *= 0.75
				hit_goalpost = true

func _check_goalkeeper_collision() -> void:
	var colliders: Array[Dictionary] = goalkeeper.get_world_colliders()
	for c in colliders:
		var center: Vector3 = c["center"]
		var rad: float = float(c["radius"])
		var dist: float = ball_pos.distance_to(center)
		var min_d: float = BALL_RADIUS + rad
		if dist < min_d and dist > 0.0001:
			var normal: Vector3 = (ball_pos - center).normalized()
			if normal.z < 0.35:
				normal.z = 0.55
			normal = normal.normalized()
			ball_pos = center + normal * (min_d + 0.01)
			var spd: float = ball_vel.length()
			ball_vel = normal * maxf(5.5, spd * 0.55)
			if not saved_by_keeper and not goal_declared:
				goal_detector.post_estado_var("nogol")
			saved_by_keeper = true
			break

func _check_goal_net_containment() -> void:
	if ball_pos.z < GOAL_LINE_Z and absf(ball_pos.x) <= GOAL_HALF_WIDTH + 0.25 and ball_pos.y <= GOAL_HEIGHT + 0.2:
		if ball_pos.z < GOAL_LINE_Z - GOAL_DEPTH + BALL_RADIUS:
			ball_pos.z = GOAL_LINE_Z - GOAL_DEPTH + BALL_RADIUS
			ball_vel.z = -ball_vel.z * 0.18
			ball_vel.x *= 0.5
			ball_vel.y *= 0.5
		if ball_pos.x < -GOAL_HALF_WIDTH + BALL_RADIUS:
			ball_pos.x = -GOAL_HALF_WIDTH + BALL_RADIUS
			ball_vel.x = -ball_vel.x * 0.2
		elif ball_pos.x > GOAL_HALF_WIDTH - BALL_RADIUS:
			ball_pos.x = GOAL_HALF_WIDTH - BALL_RADIUS
			ball_vel.x = -ball_vel.x * 0.2
		if ball_pos.y > GOAL_HEIGHT - BALL_RADIUS:
			ball_pos.y = GOAL_HEIGHT - BALL_RADIUS
			ball_vel.y = -absf(ball_vel.y) * 0.2

func _record_replay_keyframe(pct_line: float) -> void:
	var idx: int = replay_frames.size()
	var delay: float = goalkeeper.reaction_delay
	var t_norm: float = (goalkeeper.anim_time / goalkeeper.anim_duration) if (goalkeeper.reacting and flight_time >= delay and goalkeeper.anim_duration > 0.0) else 0.0
	replay_frames.append({
		"t": snappedf(flight_time, 0.001),
		"bx": snappedf(ball_pos.x, 0.001),
		"by": snappedf(ball_pos.y, 0.001),
		"bz": snappedf(ball_pos.z, 0.001),
		"gkx": snappedf(goalkeeper.gk_pos.x, 0.001),
		"gky": snappedf(goalkeeper.gk_pos.y, 0.001),
		"gkz": snappedf(goalkeeper.gk_pos.z, 0.001),
		"anim": "IdleAlert" if flight_time < delay else goalkeeper.current_anim,
		"animT": snappedf(t_norm, 0.001),
		"pct": snappedf(pct_line, 0.1),
		"velKmh": snappedf(ball_vel.length() * 3.6, 0.1)
	})
	if pct_line >= max_penetration_pct and absf(ball_pos.x) <= GOAL_HALF_WIDTH + 0.3:
		max_penetration_pct = pct_line
		critical_frame_idx = idx

func _finish_shot_turn() -> void:
	ball_in_flight = false
	var crit_frame: Dictionary = replay_frames[critical_frame_idx] if critical_frame_idx < replay_frames.size() else replay_frames.back()

	if not goal_declared:
		score_saves += 1
		kicker.trigger_reaction(false)
		if saved_by_keeper:
			outcome_detail = ("ATAJADA EN LA LÍNEA (%.1f%% - NO GOL)" % max_penetration_pct) if max_penetration_pct > 25.0 else ("¡ATAJADA DE %s! ❌" % str(teams[gk_team_idx]["gk_name"]))
		elif hit_goalpost:
			outcome_detail = ("TRAVESAÑO Y PICÓ EN LÍNEA (%.1f%% - NO GOL)" % max_penetration_pct) if max_penetration_pct > 25.0 else "PEGÓ EN EL PALO ❌"
		else:
			outcome_detail = "TIRO FUERA DEL ARCO / DESVIADO ❌"

		_show_banner("NO ES GOL ❌  " + outcome_detail, Color("#f87171"))
		if referee_watch: referee_watch.set_watch_state("nogol", "%.1f%% LÍNEA" % max_penetration_pct)
		clock_paused = true
		stadium.update_jumbotron("nogol", "%.1f%% LÍNEA • NO GOL" % max_penetration_pct)

	var payload: Dictionary = {
		"coordenadaX": float(crit_frame.get("bx", ball_pos.x)),
		"coordenadaY": float(crit_frame.get("by", ball_pos.y)),
		"velocidad": float(crit_frame.get("velKmh", 85.0)),
		"fueGol": goal_declared,
		"timestampUnity": Time.get_datetime_string_from_system(true) + "Z",
		"origen": "Godot4",
		"efectoCurva": snappedf(shot_curve, 0.01),
		"potencia": int(round(shot_power * 100.0)),
		"accionArquero": goalkeeper.current_anim,
		"resultadoDetalle": "%s vs %s • %s" % [str(teams[kicker_team_idx]["short"]), str(teams[gk_team_idx]["short"]), outcome_detail],
		"porcentajeCruzoLinea": snappedf(max_penetration_pct, 0.1),
		"framesReplay": replay_frames
	}
	goal_detector.send_disparo_to_backend(payload)

	if auto_replay:
		get_tree().create_timer(0.85).timeout.connect(func():
			if mode == "shooting":
				start_replay_playback()
		)
	else:
		get_tree().create_timer(1.55).timeout.connect(func():
			if mode == "shooting":
				_reset_to_ready_position()
		)

func start_replay_playback(custom_shot: Dictionary = {}) -> void:
	if not custom_shot.is_empty():
		if custom_shot.has("framesReplay") and typeof(custom_shot["framesReplay"]) == TYPE_ARRAY and custom_shot["framesReplay"].size() > 2:
			replay_frames.clear()
			for f in custom_shot["framesReplay"]:
				replay_frames.append(f)
		else:
			_synthesize_frames_from_historical(custom_shot)
		var best_idx: int = 0
		var best_pct: float = -1.0
		for i in range(replay_frames.size()):
			var p: float = float(replay_frames[i].get("pct", 0.0))
			if p >= best_pct:
				best_pct = p
				best_idx = i
		critical_frame_idx = best_idx

	if replay_frames.is_empty():
		return
	mode = "replay"
	replay_playing = true
	replay_index = 0.0
	if replay_panel: replay_panel.visible = true
	if bar_h_panel: bar_h_panel.visible = false
	if bar_v_panel: bar_v_panel.visible = false
	if slider_replay: slider_replay.max_value = max(1, replay_frames.size() - 1)
	if btn_replay_play: btn_replay_play.text = "⏸ Pausar"

func _synthesize_frames_from_historical(shot: Dictionary) -> void:
	replay_frames.clear()
	var tx: float = float(shot.get("coordenadaX", 0.0))
	var ty: float = maxf(BALL_RADIUS, float(shot.get("coordenadaY", 1.0)))
	var fue_gol: bool = bool(shot.get("fueGol", false))
	var end_z: float = -0.85 if fue_gol else 0.08
	var gk_anim: String = "DiveMidRight" if tx < -0.5 else ("DiveMidLeft" if tx > 0.5 else "SideStep")
	for i in range(61):
		var p: float = float(i) / 60.0
		var bx: float = lerpf(0.0, tx, p)
		var arc: float = sin(p * PI) * 0.9
		var by: float = maxf(BALL_RADIUS, lerpf(BALL_RADIUS, ty, p) + arc * (1.0 - p))
		var bz: float = lerpf(PENALTY_SPOT_Z, end_z, p)
		var pct: float = GoalDetectorScript.compute_goal_line_penetration_pct(Vector3(bx, by, bz))
		replay_frames.append({
			"t": p * 1.2, "bx": bx, "by": by, "bz": bz,
			"gkx": lerpf(0.0, clampf(tx * 0.75, -2.6, 2.6), p),
			"gky": 0.0, "gkz": 0.2, "anim": gk_anim, "animT": p,
			"pct": pct, "velKmh": float(shot.get("velocidad", 90.0))
		})

func apply_replay_frame(f_idx: float) -> void:
	if replay_frames.is_empty():
		return
	var max_i: int = replay_frames.size() - 1
	var clamped: float = clampf(f_idx, 0.0, float(max_i))
	var i0: int = int(floor(clamped))
	var i1: int = mini(max_i, i0 + 1)
	var alpha: float = clamped - float(i0)
	var f0: Dictionary = replay_frames[i0]
	var f1: Dictionary = replay_frames[i1]

	ball_pos = Vector3(
		lerpf(float(f0.get("bx", 0)), float(f1.get("bx", 0)), alpha),
		lerpf(float(f0.get("by", BALL_RADIUS)), float(f1.get("by", BALL_RADIUS)), alpha),
		lerpf(float(f0.get("bz", 0)), float(f1.get("bz", 0)), alpha)
	)
	ball_mesh.position = ball_pos

	goalkeeper.gk_pos = Vector3(
		lerpf(float(f0.get("gkx", 0)), float(f1.get("gkx", 0)), alpha),
		lerpf(float(f0.get("gky", 0)), float(f1.get("gky", 0)), alpha),
		lerpf(float(f0.get("gkz", 0.2)), float(f1.get("gkz", 0.2)), alpha)
	)
	var anim_t: float = lerpf(float(f0.get("animT", 0)), float(f1.get("animT", 0)), alpha)
	goalkeeper.apply_animation_pose(str(f0.get("anim", "IdleAlert")), anim_t, goalkeeper.gk_pos, ball_pos, saved_by_keeper, false)

	var pct: float = lerpf(float(f0.get("pct", 0)), float(f1.get("pct", 0)), alpha)
	var t_sec: float = lerpf(float(f0.get("t", 0)), float(f1.get("t", 0)), alpha)
	if slider_replay: slider_replay.set_value_no_signal(clamped)
	if lbl_replay_time: lbl_replay_time.text = "F:%d/%d • %.2fs • GLT:%.0f%%" % [i0, max_i, t_sec, pct]
	stadium.update_ball_trail_3d(replay_frames, i0 + 1)
	stadium.update_stadium_dynamics(0.016, sim_time, ball_pos, pct, show_laser, show_hawkeye)

func _reset_to_ready_position() -> void:
	mode = "live"
	replay_playing = false
	ball_in_flight = false
	mouse_charging = false
	osc_active = false
	if replay_panel: replay_panel.visible = false
	if bar_h_panel: bar_h_panel.visible = (control_mode == "two_bars")
	if bar_v_panel: bar_v_panel.visible = (control_mode == "two_bars")
	if lbl_mode_chip:
		var is_bars: bool = (control_mode == "two_bars")
		lbl_mode_chip.text = "🎮 MODO 2 BARRAS [ESPACIO]" if is_bars else "🖱️ MODO MOUSE: Mantené Clic Izq en el Arco (Subí/Bajá = Efecto Comba)"
		lbl_mode_chip.modulate = Color("#4ade80") if is_bars else Color("#38bdf8")
	if btn_osc: btn_osc.text = "🎯 Iniciar 2 Barras (Espacio)"
	stadium.update_charge_arrow_3d(false, ball_pos, 0, 0, 0, 0)
	stadium.update_ball_trail_3d([], 0)

	ball_pos = Vector3(0.0, BALL_RADIUS, PENALTY_SPOT_Z)
	ball_vel = Vector3.ZERO
	ball_mesh.position = ball_pos
	kicker.reset_ready()
	goalkeeper.gk_pos = Vector3(-5.2 if goalkeeper.difficulty == "off" else 0.0, 0.0, 0.5 if goalkeeper.difficulty == "off" else 0.22)
	goalkeeper.current_anim = "IdleAlert"
	goalkeeper.reacting = false
	if referee_watch: referee_watch.set_watch_state("idle", "GLT 240Hz")
	clock_paused = false
	_update_gk_status_ui()

func _update_two_bar_oscillator(dt: float) -> void:
	if osc_phase == 0:
		shot_x += osc_speed * osc_dir * dt
		if shot_x >= MAX_AIM_X_NORM: shot_x = MAX_AIM_X_NORM; osc_dir = -1.0
		elif shot_x <= -MAX_AIM_X_NORM: shot_x = -MAX_AIM_X_NORM; osc_dir = 1.0
		if slider_x: slider_x.set_value_no_signal(shot_x)
	elif osc_phase == 1:
		shot_y += osc_speed * 0.85 * osc_dir * dt
		if shot_y >= MAX_AIM_Y_NORM: shot_y = MAX_AIM_Y_NORM; osc_dir = -1.0
		elif shot_y <= 0.0: shot_y = 0.0; osc_dir = 1.0
		if slider_y: slider_y.set_value_no_signal(shot_y)

func _advance_two_bar_oscillator() -> void:
	if not osc_active:
		osc_active = true
		osc_phase = 0
		osc_dir = 1.0
		if btn_osc: btn_osc.text = "BARRA 1: Fijar Dirección ↔ (Espacio)"
		return
	if osc_phase == 0:
		osc_phase = 1
		osc_dir = 1.0
		if btn_osc: btn_osc.text = "BARRA 2: Fijar Altura ↕ y Patear"
	else:
		osc_active = false
		if btn_osc: btn_osc.text = "🎯 Iniciar 2 Barras (Espacio)"
		execute_shot()

func _update_graphic_bars_ui() -> void:
	if bar_h_marker:
		var norm_h: float = clampf((shot_x + MAX_AIM_X_NORM) / (2.0 * MAX_AIM_X_NORM), 0.0, 1.0)
		bar_h_marker.position.x = norm_h * (BAR_H_WIDTH - 8.0)
		var out_h: bool = absf(shot_x) > 1.0
		bar_h_marker.color = Color("#ef4444") if out_h else (Color("#facc15") if (osc_active and osc_phase == 0) else Color("#38bdf8"))
		if lbl_bar_h_status:
			lbl_bar_h_status.text = "DIRECCIÓN ↔: %+.2fm %s" % [shot_x * GOAL_HALF_WIDTH, "[FUERA ⚠️]" if out_h else "[ARCO ✅]"]
			lbl_bar_h_status.modulate = Color("#f87171") if out_h else Color("#4ade80")

	if bar_v_marker:
		var norm_v: float = clampf(1.0 - (shot_y / MAX_AIM_Y_NORM), 0.0, 1.0)
		bar_v_marker.position.y = norm_v * (BAR_V_HEIGHT - 8.0)
		var out_v: bool = shot_y > 1.0
		bar_v_marker.color = Color("#ef4444") if out_v else (Color("#facc15") if (osc_active and osc_phase == 1) else Color("#38bdf8"))
		if lbl_bar_v_status:
			lbl_bar_v_status.text = "FUERA ⚠️" if out_v else "ALTURA ↕"
			lbl_bar_v_status.modulate = Color("#f87171") if out_v else Color("#4ade80")

func _raycast_goal_plane(screen_pos: Vector2) -> Variant:
	var cam: Camera3D = cameras.get(active_cam_key, cameras["main"])
	if not cam: return null
	var ray_orig: Vector3 = cam.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = cam.project_ray_normal(screen_pos)
	return Plane(Vector3(0, 0, 1), GOAL_LINE_Z).intersects_ray(ray_orig, ray_dir)

func _unhandled_input(event: InputEvent) -> void:
	if mode == "menu":
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			if drawer_panel: drawer_panel.visible = not drawer_panel.visible
		elif event.keycode == KEY_ESCAPE:
			if mode == "replay" or mouse_charging or osc_active:
				_reset_to_ready_position()
			elif drawer_panel and drawer_panel.visible:
				drawer_panel.visible = false
		elif event.keycode == KEY_SPACE:
			if mode == "replay":
				replay_playing = not replay_playing
				if btn_replay_play: btn_replay_play.text = "⏸ Pausar" if replay_playing else "▶ Reproducir"
			elif mode == "live":
				if control_mode != "two_bars":
					set_control_mode("two_bars")
				_advance_two_bar_oscillator()
		elif event.keycode == KEY_1: set_camera_mode("main")
		elif event.keycode == KEY_2: set_camera_mode("varLeft")
		elif event.keycode == KEY_3: set_camera_mode("varRight")
		elif event.keycode == KEY_4: set_camera_mode("topDown")
		elif event.keycode == KEY_5: set_camera_mode("behindNet")
		elif event.keycode == KEY_6: set_camera_mode("gkPov")
		elif event.keycode == KEY_7: set_camera_mode("freeOrbit")

	if event is InputEventMouseButton:
		if active_cam_key == "freeOrbit":
			if event.button_index == MOUSE_BUTTON_LEFT: orbit_dragging = event.pressed
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP: orbit_radius = maxf(2.0, orbit_radius - 0.5)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN: orbit_radius = minf(22.0, orbit_radius + 0.5)
			return

		if event.button_index == MOUSE_BUTTON_LEFT and control_mode == "mouse_arrow":
			var drawer_open: bool = drawer_panel != null and drawer_panel.visible
			var max_click_x: float = 1170.0 if drawer_open else 1580.0
			if event.pressed and mode == "live" and event.position.x < max_click_x and event.position.y > 70.0 and event.position.y < 825.0:
				var hit = _raycast_goal_plane(event.position)
				if hit != null:
					var hpt: Vector3 = hit
					if absf(hpt.x) <= GOAL_HALF_WIDTH * MAX_AIM_X_NORM * 1.15 and hpt.y >= -0.2 and hpt.y <= GOAL_HEIGHT * MAX_AIM_Y_NORM * 1.15:
						osc_active = false
						mouse_charging = true
						mouse_charge_dir = 1.0
						mouse_charge_start_y = event.position.y
						shot_x = clampf(hpt.x / GOAL_HALF_WIDTH, -MAX_AIM_X_NORM, MAX_AIM_X_NORM)
						shot_y = clampf(maxf(0.02, hpt.y) / GOAL_HEIGHT, 0.0, MAX_AIM_Y_NORM)
						shot_power = 0.22
						shot_curve = 0.0
						_sync_sliders()
			elif not event.pressed and mouse_charging:
				mouse_charging = false
				stadium.update_charge_arrow_3d(false, ball_pos, 0, 0, 0, 0)
				execute_shot()

	if event is InputEventMouseMotion:
		if orbit_dragging and active_cam_key == "freeOrbit":
			orbit_theta -= event.relative.x * 0.008
			orbit_phi = clampf(orbit_phi - event.relative.y * 0.008, 0.15, PI * 0.48)
		elif mouse_charging and mode == "live":
			var delta_y_px: float = mouse_charge_start_y - event.position.y
			shot_curve = clampf(delta_y_px / 115.0, -1.0, 1.0)
			if slider_curve: slider_curve.set_value_no_signal(shot_curve)

func run_scenario_preset(preset: String) -> void:
	if drawer_panel: drawer_panel.visible = false
	if preset == "top_corner_goal":
		shot_x = -0.82; shot_y = 0.86; shot_power = 0.92; shot_curve = -0.65
		_sync_sliders(); execute_shot()
	elif preset == "crossbar_line_no_goal":
		shot_x = 0.15; shot_y = 0.99; shot_power = 0.85; shot_curve = 0.0
		_sync_sliders()
		execute_shot({"x": 0.15, "y": 0.99, "power": 0.85, "direct_velocity": Vector3(0.45, 5.18, -22.0), "spin_y": 0.0})
	elif preset == "save_on_line":
		goalkeeper.difficulty = "line_drama"
		shot_x = 0.45; shot_y = 0.35; shot_power = 0.72; shot_curve = 0.2
		_sync_sliders(); execute_shot()
	elif preset == "post_and_in":
		shot_x = 0.94; shot_y = 0.38; shot_power = 0.88; shot_curve = -0.35
		_sync_sliders(); execute_shot()

func _sync_sliders() -> void:
	if slider_x: slider_x.set_value_no_signal(shot_x)
	if slider_y: slider_y.set_value_no_signal(shot_y)
	if slider_power: slider_power.set_value_no_signal(shot_power)
	if slider_curve: slider_curve.set_value_no_signal(shot_curve)

func _update_gk_status_ui() -> void:
	if lbl_ai_stats:
		if goalkeeper.difficulty == "off":
			lbl_ai_stats.text = "Sin Arquero (Arco libre)"
		else:
			var p: Dictionary = GoalkeeperControllerScript.DIFFICULTY_PROFILES.get(goalkeeper.difficulty, GoalkeeperControllerScript.DIFFICULTY_PROFILES["normal"])
			lbl_ai_stats.text = "IA: %dms • Comba %d%% • Error ±%.2fm" % [int(float(p["reaction_delay"]) * 1000.0), int(float(p["curve_read"]) * 100.0), float(p["error_x"])]

func _show_banner(txt: String, col: Color) -> void:
	if not lbl_banner: return
	lbl_banner.text = txt
	lbl_banner.modulate = col
	lbl_banner.visible = true
	get_tree().create_timer(2.2).timeout.connect(func():
		if lbl_banner: lbl_banner.visible = false
	)

func _on_history_loaded(shots: Array, latency_ms: int) -> void:
	_last_history_shots = shots
	var total: int = shots.size()
	var goals: int = 0
	for s in shots:
		if typeof(s) == TYPE_DICTIONARY and bool(s.get("fueGol", false)):
			goals += 1
	var pct: float = (float(goals) / float(total) * 100.0) if total > 0 else 0.0
	if lbl_kpi_shots: lbl_kpi_shots.text = "Tiros: %d  |" % total
	if lbl_kpi_goals: lbl_kpi_goals.text = "Goles: %.1f%%  |" % pct
	if lbl_kpi_lat: lbl_kpi_lat.text = "API: %d ms" % latency_ms

	if not vbox_history: return
	for ch in vbox_history.get_children():
		ch.queue_free()

	var count: int = mini(10, shots.size())
	for i in range(count):
		var item: Dictionary = shots[i]
		var btn: Button = Button.new()
		var fg: bool = bool(item.get("fueGol", false))
		var vel: float = float(item.get("velocidad", 85.0))
		var orig: String = str(item.get("origen", "Godot4"))
		btn.text = "%s (%.0f km/h) [%s] • 🎥" % ["⚽ GOL" if fg else "❌ NO GOL", vel, orig]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(func():
			if drawer_panel: drawer_panel.visible = false
			start_replay_playback(item)
		)
		vbox_history.add_child(btn)

func _create_dark_panel_style(border_col: Color = Color("#1e3a5f"), alpha: float = 0.86) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.06, 0.12, alpha)
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _build_clean_hud_and_start_menu() -> void:
	var canvas: CanvasLayer = CanvasLayer.new()
	add_child(canvas)

	# ══════════════════════════════════════════════════════════════════════════
	# A. HUD BROADCAST MINIMALISTA (100% DEL ARCO DESPEJADO)
	# ══════════════════════════════════════════════════════════════════════════
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(hud_root)

	# 1. Marcador TV Superior Izquierdo (1 sola línea limpia)
	var score_pill: PanelContainer = PanelContainer.new()
	score_pill.position = Vector2(18, 14)
	score_pill.add_theme_stylebox_override("panel", _create_dark_panel_style(Color("#38bdf8"), 0.82))
	hud_root.add_child(score_pill)
	lbl_scoreboard = Label.new()
	lbl_scoreboard.text = "  ⚽ ARG 0 - 0 BRA   |   45:00   |   CAM 1   |   GLT: 0%  "
	lbl_scoreboard.add_theme_font_size_override("font_size", 15)
	lbl_scoreboard.modulate = Color("#f8fafc")
	score_pill.add_child(lbl_scoreboard)

	# Chip discreto debajo del marcador con el modo de disparo activo
	lbl_mode_chip = Label.new()
	lbl_mode_chip.position = Vector2(22, 56)
	lbl_mode_chip.add_theme_font_size_override("font_size", 12)
	lbl_mode_chip.modulate = Color("#38bdf8")
	hud_root.add_child(lbl_mode_chip)

	# Indicador discreto de enlace con la Cabina VAR Web Multicámara
	lbl_var_link = Label.new()
	lbl_var_link.position = Vector2(22, 74)
	lbl_var_link.text = "📡 CABINA VAR 4x: CONECTANDO..."
	lbl_var_link.add_theme_font_size_override("font_size", 11)
	lbl_var_link.modulate = Color("#fbbf24")
	hud_root.add_child(lbl_var_link)

	# 2. Smartwatch Oficial del Árbitro FIFA (Esquina Superior Derecha, Vistoso y Animado)
	referee_watch = RefereeWatchScript.new()
	referee_watch.position = Vector2(1432, 10)
	referee_watch.base_pos = Vector2(1432, 10)
	hud_root.add_child(referee_watch)

	# Botón compacto para desplegar/ocultar el Cajón Lateral de Controles & VAR
	var btn_drawer: Button = Button.new()
	btn_drawer.text = "⚙️ Panel & VAR (Tab)"
	btn_drawer.position = Vector2(1262, 16)
	btn_drawer.custom_minimum_size = Vector2(160, 34)
	btn_drawer.pressed.connect(func():
		if drawer_panel: drawer_panel.visible = not drawer_panel.visible
	)
	hud_root.add_child(btn_drawer)

	# 3. Banner Central de Resolución
	lbl_banner = Label.new()
	lbl_banner.position = Vector2(460, 96)
	lbl_banner.add_theme_font_size_override("font_size", 28)
	lbl_banner.visible = false
	hud_root.add_child(lbl_banner)

	# 4. Las 2 Barras Gráficas (Ubicadas en los bordes externos para NO tapar el arco, visibles solo en Opción 2)
	bar_h_panel = PanelContainer.new()
	bar_h_panel.position = Vector2(610, 772)
	bar_h_panel.add_theme_stylebox_override("panel", _create_dark_panel_style(Color("#10b981"), 0.84))
	hud_root.add_child(bar_h_panel)
	var vb_bh: VBoxContainer = VBoxContainer.new()
	bar_h_panel.add_child(vb_bh)
	lbl_bar_h_status = Label.new()
	lbl_bar_h_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_bar_h_status.add_theme_font_size_override("font_size", 11)
	vb_bh.add_child(lbl_bar_h_status)
	var bar_h_track: Control = Control.new()
	bar_h_track.custom_minimum_size = Vector2(BAR_H_WIDTH, 16)
	vb_bh.add_child(bar_h_track)

	var out_frac_x: float = (MAX_AIM_X_NORM - 1.0) / (2.0 * MAX_AIM_X_NORM)
	var out_w_px: float = BAR_H_WIDTH * out_frac_x
	var in_w_px: float = BAR_H_WIDTH - 2.0 * out_w_px
	_add_color_rect(bar_h_track, Vector2(0, 1), Vector2(out_w_px, 14), Color(0.94, 0.27, 0.27, 0.7))
	_add_color_rect(bar_h_track, Vector2(out_w_px, 1), Vector2(in_w_px, 14), Color(0.06, 0.72, 0.50, 0.7))
	_add_color_rect(bar_h_track, Vector2(out_w_px + in_w_px, 1), Vector2(out_w_px, 14), Color(0.94, 0.27, 0.27, 0.7))
	bar_h_marker = _add_color_rect(bar_h_track, Vector2(BAR_H_WIDTH * 0.5, 0), Vector2(8, 16), Color("#38bdf8"))

	bar_v_panel = PanelContainer.new()
	bar_v_panel.position = Vector2(1510, 320)
	bar_v_panel.add_theme_stylebox_override("panel", _create_dark_panel_style(Color("#38bdf8"), 0.84))
	hud_root.add_child(bar_v_panel)
	var vb_bv: VBoxContainer = VBoxContainer.new()
	bar_v_panel.add_child(vb_bv)
	lbl_bar_v_status = Label.new()
	lbl_bar_v_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_bar_v_status.add_theme_font_size_override("font_size", 10)
	vb_bv.add_child(lbl_bar_v_status)
	var bar_v_track: Control = Control.new()
	bar_v_track.custom_minimum_size = Vector2(32, BAR_V_HEIGHT)
	vb_bv.add_child(bar_v_track)

	var out_frac_y: float = (MAX_AIM_Y_NORM - 1.0) / MAX_AIM_Y_NORM
	var out_h_px: float = BAR_V_HEIGHT * out_frac_y
	var in_h_px: float = BAR_V_HEIGHT - out_h_px
	_add_color_rect(bar_v_track, Vector2(6, 0), Vector2(20, out_h_px), Color(0.94, 0.27, 0.27, 0.7))
	_add_color_rect(bar_v_track, Vector2(6, out_h_px), Vector2(20, in_h_px), Color(0.06, 0.72, 0.50, 0.7))
	bar_v_marker = _add_color_rect(bar_v_track, Vector2(2, BAR_V_HEIGHT * 0.5), Vector2(28, 8), Color("#38bdf8"))

	# 5. Barra Inferior Ultracompacta de Cámaras (1 sola fila de 44px de alto)
	var cam_bar: PanelContainer = PanelContainer.new()
	cam_bar.position = Vector2(18, 838)
	cam_bar.add_theme_stylebox_override("panel", _create_dark_panel_style(Color("#1e3a5f"), 0.80))
	hud_root.add_child(cam_bar)
	var hb_cams: HBoxContainer = HBoxContainer.new()
	cam_bar.add_child(hb_cams)
	var cam_keys: Array[String] = ["main", "varLeft", "varRight", "topDown", "behindNet", "gkPov", "freeOrbit"]
	var cam_lbls: Array[String] = ["[1] Ejecutor", "[2] Línea Izq", "[3] Línea Der", "[4] Hawk-Eye", "[5] Red", "[6] POV Arq", "[7] Drone"]
	for i in range(cam_keys.size()):
		var b: Button = Button.new()
		b.text = cam_lbls[i]
		var ck: String = cam_keys[i]
		b.pressed.connect(func(): set_camera_mode(ck))
		hb_cams.add_child(b)

	var btn_rpl_open: Button = Button.new()
	btn_rpl_open.text = "🎥 Ver Replay"
	btn_rpl_open.pressed.connect(func(): start_replay_playback())
	hb_cams.add_child(btn_rpl_open)

	var btn_teams: Button = Button.new()
	btn_teams.text = "🔄 Cambiar Equipos"
	btn_teams.pressed.connect(func(): _show_start_menu())
	hb_cams.add_child(btn_teams)

	# 6. Consola VAR Contextual (SOLO aparece durante Modo Replay VAR)
	replay_panel = PanelContainer.new()
	replay_panel.position = Vector2(18, 720)
	replay_panel.custom_minimum_size = Vector2(1020, 108)
	replay_panel.add_theme_stylebox_override("panel", _create_dark_panel_style(Color("#facc15"), 0.90))
	replay_panel.visible = false
	hud_root.add_child(replay_panel)
	var vb_rpl: VBoxContainer = VBoxContainer.new()
	replay_panel.add_child(vb_rpl)

	var hb_rpl_s: HBoxContainer = HBoxContainer.new()
	vb_rpl.add_child(hb_rpl_s)
	slider_replay = HSlider.new()
	slider_replay.custom_minimum_size = Vector2(780, 22)
	slider_replay.min_value = 0; slider_replay.max_value = 60; slider_replay.step = 0.25
	slider_replay.value_changed.connect(func(v: float):
		if not replay_frames.is_empty():
			mode = "replay"; replay_playing = false
			if btn_replay_play: btn_replay_play.text = "▶ Reproducir"
			replay_index = v; apply_replay_frame(replay_index)
	)
	hb_rpl_s.add_child(slider_replay)
	lbl_replay_time = Label.new()
	lbl_replay_time.text = "F:0/0 • 0.00s • GLT:0%"
	hb_rpl_s.add_child(lbl_replay_time)

	var hb_rpl_b: HBoxContainer = HBoxContainer.new()
	vb_rpl.add_child(hb_rpl_b)
	btn_replay_play = Button.new()
	btn_replay_play.text = "⏸ Pausar"
	btn_replay_play.pressed.connect(func():
		replay_playing = not replay_playing
		btn_replay_play.text = "⏸ Pausar" if replay_playing else "▶ Reproducir"
	)
	hb_rpl_b.add_child(btn_replay_play)

	var btn_prev: Button = Button.new(); btn_prev.text = "⏮ -1F"
	btn_prev.pressed.connect(func():
		if not replay_frames.is_empty():
			replay_playing = false; replay_index = maxf(0.0, floor(replay_index) - 1.0); apply_replay_frame(replay_index)
	)
	hb_rpl_b.add_child(btn_prev)

	var btn_next: Button = Button.new(); btn_next.text = "⏭ +1F"
	btn_next.pressed.connect(func():
		if not replay_frames.is_empty():
			replay_playing = false; replay_index = minf(float(replay_frames.size() - 1), floor(replay_index) + 1.0); apply_replay_frame(replay_index)
	)
	hb_rpl_b.add_child(btn_next)

	var btn_crit: Button = Button.new(); btn_crit.text = "🎯 Punto Crítico Línea (Hawk-Eye)"
	btn_crit.pressed.connect(func():
		if not replay_frames.is_empty():
			replay_playing = false; replay_index = float(critical_frame_idx); set_camera_mode("topDown"); apply_replay_frame(replay_index)
	)
	hb_rpl_b.add_child(btn_crit)

	var btn_live: Button = Button.new(); btn_live.text = "⏹ Volver a Vivo (Esc)"
	btn_live.pressed.connect(func(): _reset_to_ready_position())
	hb_rpl_b.add_child(btn_live)

	# 7. Cajón Lateral Desplegable (OCULTO por defecto -> se abre con Tab o ⚙️)
	drawer_panel = PanelContainer.new()
	drawer_panel.position = Vector2(1180, 62)
	drawer_panel.custom_minimum_size = Vector2(400, 820)
	drawer_panel.add_theme_stylebox_override("panel", _create_dark_panel_style(Color("#38bdf8"), 0.94))
	drawer_panel.visible = false
	hud_root.add_child(drawer_panel)

	var vb_dr: VBoxContainer = VBoxContainer.new()
	drawer_panel.add_child(vb_dr)

	var hb_dr_hdr: HBoxContainer = HBoxContainer.new()
	vb_dr.add_child(hb_dr_hdr)
	var lbl_dr_t: Label = Label.new()
	lbl_dr_t.text = "⚙️ PANEL DE CONTROL & CABINA VAR"
	lbl_dr_t.modulate = Color("#facc15")
	lbl_dr_t.custom_minimum_size = Vector2(300, 24)
	hb_dr_hdr.add_child(lbl_dr_t)
	var btn_close_dr: Button = Button.new()
	btn_close_dr.text = "✖ Cerrar"
	btn_close_dr.pressed.connect(func(): drawer_panel.visible = false)
	hb_dr_hdr.add_child(btn_close_dr)

	opt_control_mode = OptionButton.new()
	opt_control_mode.add_item("🖱️ Opción 1: Mouse (Flecha 3D + Carambola)", 0)
	opt_control_mode.add_item("🎮 Opción 2: 2 Barras Gráficas (Espacio)", 1)
	opt_control_mode.item_selected.connect(func(idx: int): set_control_mode("mouse_arrow" if idx == 0 else "two_bars"))
	vb_dr.add_child(opt_control_mode)

	slider_x = _add_slider_row(vb_dr, "Dirección X (±5.3m)", -MAX_AIM_X_NORM, MAX_AIM_X_NORM, 0.01, shot_x, func(v: float): shot_x = v)
	slider_y = _add_slider_row(vb_dr, "Altura Y (0..3.5m)", 0.0, MAX_AIM_Y_NORM, 0.01, shot_y, func(v: float): shot_y = v)
	slider_power = _add_slider_row(vb_dr, "Potencia", 0.18, 1.0, 0.01, shot_power, func(v: float): shot_power = v)
	slider_curve = _add_slider_row(vb_dr, "Efecto Carambola", -1.0, 1.0, 0.05, shot_curve, func(v: float): shot_curve = v)

	var hb_sh: HBoxContainer = HBoxContainer.new()
	vb_dr.add_child(hb_sh)
	var btn_sh: Button = Button.new(); btn_sh.text = "⚡ PATEAR AHORA"; btn_sh.custom_minimum_size = Vector2(180, 32)
	btn_sh.pressed.connect(func(): drawer_panel.visible = false; execute_shot())
	hb_sh.add_child(btn_sh)
	btn_osc = Button.new(); btn_osc.text = "🎯 2 Barras"; btn_osc.custom_minimum_size = Vector2(185, 32)
	btn_osc.pressed.connect(func(): drawer_panel.visible = false; set_control_mode("two_bars"); _advance_two_bar_oscillator())
	hb_sh.add_child(btn_osc)

	chk_auto_replay = CheckButton.new()
	chk_auto_replay.text = "⚡ Activar Auto-Replay VAR automático"
	chk_auto_replay.button_pressed = auto_replay
	chk_auto_replay.toggled.connect(func(v: bool): auto_replay = v)
	vb_dr.add_child(chk_auto_replay)

	var grid_pre: GridContainer = GridContainer.new(); grid_pre.columns = 2
	vb_dr.add_child(grid_pre)
	var pre_keys: Array[String] = ["top_corner_goal", "crossbar_line_no_goal", "save_on_line", "post_and_in"]
	var pre_lbls: Array[String] = ["🟢 Gol al Ángulo", "🟡 Travesaño/Línea", "🧤 Atajada en Línea", "⚽ Palo y Gol"]
	for i in range(pre_keys.size()):
		var bp: Button = Button.new(); bp.text = pre_lbls[i]; bp.custom_minimum_size = Vector2(182, 28)
		var pk: String = pre_keys[i]
		bp.pressed.connect(func(): run_scenario_preset(pk))
		grid_pre.add_child(bp)

	vb_dr.add_child(HSeparator.new())
	var lbl_d: Label = Label.new(); lbl_d.text = "🧤 DIFICULTAD IA DEL ARQUERO:"; lbl_d.modulate = Color("#facc15")
	vb_dr.add_child(lbl_d)

	opt_difficulty = OptionButton.new()
	var diff_keys: Array[String] = ["rookie", "normal", "pro", "elite", "line_drama", "off"]
	var diff_names: Array[String] = [
		"1. Principiante (25%)", "2. Normal (50%)", "3. Difícil (75%)",
		"4. Modo Dibu Martínez ⭐ (95%)", "5. Polémica VAR (Línea)", "0. Sin Arquero"
	]
	for idx in range(diff_names.size()): opt_difficulty.add_item(diff_names[idx], idx)
	opt_difficulty.selected = 3
	opt_difficulty.item_selected.connect(func(idx: int):
		goalkeeper.difficulty = diff_keys[idx]
		_reset_to_ready_position()
	)
	vb_dr.add_child(opt_difficulty)
	lbl_ai_stats = Label.new(); lbl_ai_stats.modulate = Color("#38bdf8"); vb_dr.add_child(lbl_ai_stats)

	vb_dr.add_child(HSeparator.new())
	var lbl_h: Label = Label.new(); lbl_h.text = "📊 HISTORIAL MONGODB (.NET 8):"; lbl_h.modulate = Color("#4ade80")
	vb_dr.add_child(lbl_h)
	var hb_kpi: HBoxContainer = HBoxContainer.new(); vb_dr.add_child(hb_kpi)
	lbl_kpi_shots = Label.new(); lbl_kpi_shots.text = "Tiros: 0 |"; hb_kpi.add_child(lbl_kpi_shots)
	lbl_kpi_goals = Label.new(); lbl_kpi_goals.text = "Goles: 0% |"; hb_kpi.add_child(lbl_kpi_goals)
	lbl_kpi_lat = Label.new(); lbl_kpi_lat.text = "API: --ms"; hb_kpi.add_child(lbl_kpi_lat)

	var scroll: ScrollContainer = ScrollContainer.new(); scroll.custom_minimum_size = Vector2(370, 220)
	vb_dr.add_child(scroll)
	vbox_history = VBoxContainer.new(); scroll.add_child(vbox_history)

	# ══════════════════════════════════════════════════════════════════════════
	# B. MENÚ DE INICIO — SELECCIÓN DE LOS 10 EQUIPOS (PATEADOR vs ARQUERO)
	# ══════════════════════════════════════════════════════════════════════════
	menu_overlay = ColorRect.new()
	menu_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_overlay.color = Color(0.02, 0.05, 0.11, 0.72)
	canvas.add_child(menu_overlay)

	var menu_card: PanelContainer = PanelContainer.new()
	menu_card.position = Vector2(460, 145)
	menu_card.custom_minimum_size = Vector2(680, 560)
	menu_card.add_theme_stylebox_override("panel", _create_dark_panel_style(Color("#facc15"), 0.94))
	menu_overlay.add_child(menu_card)

	var vb_m: VBoxContainer = VBoxContainer.new()
	vb_m.add_theme_constant_override("separation", 14)
	menu_card.add_child(vb_m)

	var lbl_m_title: Label = Label.new()
	lbl_m_title.text = "⚽ GOALLINE v2.0 — TANDA DE PENALES 3D & VAR"
	lbl_m_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_m_title.add_theme_font_size_override("font_size", 24)
	lbl_m_title.modulate = Color("#facc15")
	vb_m.add_child(lbl_m_title)

	var lbl_m_sub: Label = Label.new()
	lbl_m_sub.text = "Seleccioná el equipo que patea, el equipo que ataja y el modo de control"
	lbl_m_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_m_sub.modulate = Color("#94a3b8")
	vb_m.add_child(lbl_m_sub)
	vb_m.add_child(HSeparator.new())

	# Selectores de los 10 Equipos
	var hb_teams: HBoxContainer = HBoxContainer.new()
	hb_teams.add_theme_constant_override("separation", 24)
	vb_m.add_child(hb_teams)

	var vb_t_kick: VBoxContainer = VBoxContainer.new()
	vb_t_kick.custom_minimum_size = Vector2(305, 80)
	hb_teams.add_child(vb_t_kick)
	var lbl_tk: Label = Label.new(); lbl_tk.text = "👟 EQUIPO QUE PATEA (EJECUTOR):"; lbl_tk.modulate = Color("#38bdf8")
	vb_t_kick.add_child(lbl_tk)
	opt_menu_kicker = OptionButton.new()
	opt_menu_kicker.custom_minimum_size = Vector2(300, 40)
	vb_t_kick.add_child(opt_menu_kicker)

	var vb_t_gk: VBoxContainer = VBoxContainer.new()
	vb_t_gk.custom_minimum_size = Vector2(305, 80)
	hb_teams.add_child(vb_t_gk)
	var lbl_tg: Label = Label.new(); lbl_tg.text = "🧤 EQUIPO QUE ATAJA (ARQUERO):"; lbl_tg.modulate = Color("#4ade80")
	vb_t_gk.add_child(lbl_tg)
	opt_menu_gk = OptionButton.new()
	opt_menu_gk.custom_minimum_size = Vector2(300, 40)
	vb_t_gk.add_child(opt_menu_gk)

	for i in range(teams.size()):
		var t: Dictionary = teams[i]
		opt_menu_kicker.add_item("[%s] %s (%s #%s)" % [str(t["short"]), str(t["name"]), str(t["kicker_name"]), str(t["kicker_num"])], i)
		opt_menu_gk.add_item("[%s] %s (%s #%s)" % [str(t["short"]), str(t["name"]), str(t["gk_name"]), str(t["gk_num"])], i)

	opt_menu_kicker.selected = kicker_team_idx
	opt_menu_gk.selected = gk_team_idx
	opt_menu_kicker.item_selected.connect(func(idx: int): kicker_team_idx = idx; _apply_selected_teams())
	opt_menu_gk.item_selected.connect(func(idx: int): gk_team_idx = idx; _apply_selected_teams())

	# Selector de Dificultad en el Menú de Inicio
	var lbl_md: Label = Label.new(); lbl_md.text = "🧠 DIFICULTAD IA DEL ARQUERO:"; lbl_md.modulate = Color("#facc15")
	vb_m.add_child(lbl_md)
	opt_menu_diff = OptionButton.new()
	opt_menu_diff.custom_minimum_size = Vector2(630, 38)
	for idx in range(diff_names.size()): opt_menu_diff.add_item(diff_names[idx], idx)
	opt_menu_diff.selected = 3
	vb_m.add_child(opt_menu_diff)

	# Selector de Método de Disparo en el Menú de Inicio
	var lbl_mc: Label = Label.new(); lbl_mc.text = "🎯 MÉTODO DE DISPARO (AMBOS PERMITEN TIROS FUERA DEL ARCO):"; lbl_mc.modulate = Color("#38bdf8")
	vb_m.add_child(lbl_mc)
	opt_menu_ctrl = OptionButton.new()
	opt_menu_ctrl.custom_minimum_size = Vector2(630, 38)
	opt_menu_ctrl.add_item("🖱️ Opción 1: Clic Izquierdo Mantenido (Flecha 3D Fuerza + Subir/Bajar Mouse = Efecto Carambola)", 0)
	opt_menu_ctrl.add_item("🎮 Opción 2: Dos Barras Gráficas con Barra Espaciadora (Dirección ↔ y Altura ↕)", 1)
	opt_menu_ctrl.selected = 0
	vb_m.add_child(opt_menu_ctrl)

	vb_m.add_child(HSeparator.new())
	var btn_play: Button = Button.new()
	btn_play.text = "⚽ INICIAR PARTIDO EN LA BOMBONERA"
	btn_play.custom_minimum_size = Vector2(630, 56)
	btn_play.add_theme_font_size_override("font_size", 20)
	btn_play.pressed.connect(func(): _start_match_from_menu())
	vb_m.add_child(btn_play)

func _add_color_rect(parent: Control, pos: Vector2, sz: Vector2, col: Color) -> ColorRect:
	var r: ColorRect = ColorRect.new()
	r.position = pos; r.size = sz; r.color = col
	parent.add_child(r)
	return r

func _add_slider_row(parent: VBoxContainer, title: String, min_v: float, max_v: float, step_v: float, init_v: float, cb: Callable) -> HSlider:
	var hb: HBoxContainer = HBoxContainer.new()
	parent.add_child(hb)
	var lbl: Label = Label.new(); lbl.text = title; lbl.custom_minimum_size = Vector2(180, 20)
	hb.add_child(lbl)
	var s: HSlider = HSlider.new()
	s.custom_minimum_size = Vector2(185, 20); s.min_value = min_v; s.max_value = max_v; s.step = step_v; s.value = init_v
	s.value_changed.connect(cb)
	hb.add_child(s)
	return s

# =============================================================================
# API DE STREAMING MULTICAMARA & CONTROL REMOTO DESDE CABINA VAR WEB
# =============================================================================

func get_camera_by_key(cam_key: String) -> Camera3D:
	return cameras.get(cam_key, null)

func _on_var_stream_state_changed(connected: bool) -> void:
	if not lbl_var_link:
		return
	if connected:
		lbl_var_link.text = "📡 CABINA VAR 4x: LIVE (%s)" % goal_detector.get_backend_base_url()
		lbl_var_link.modulate = Color("#34d399")
	else:
		lbl_var_link.text = "📡 CABINA VAR 4x: OFFLINE (Reintentando...)"
		lbl_var_link.modulate = Color("#fbbf24")

func build_var_telemetry_snapshot(slot_keys: Array[String]) -> Dictionary:
	var kt: Dictionary = teams[kicker_team_idx] if kicker_team_idx < teams.size() else {"short": "LOC"}
	var gt: Dictionary = teams[gk_team_idx] if gk_team_idx < teams.size() else {"short": "VIS"}
	var cur_pct: float = GoalDetectorScript.compute_goal_line_penetration_pct(ball_pos)
	var rear_edge_cm: float = -(ball_pos.z + BALL_RADIUS) * 100.0
	var vel_kmh: float = ball_vel.length() * 3.6
	if mode == "replay" and not replay_frames.is_empty():
		var idx: int = clampi(int(round(replay_index)), 0, replay_frames.size() - 1)
		vel_kmh = float(replay_frames[idx].get("velKmh", vel_kmh))
		cur_pct = float(replay_frames[idx].get("pct", cur_pct))

	var watch_state: String = "idle"
	if goal_declared:
		watch_state = "gol"
	elif mode == "replay" or (not ball_in_flight and outcome_detail != "ESPERANDO DISPARO"):
		watch_state = "gol" if goal_declared else "nogol"

	return {
		"type": "telemetry",
		"mode": mode,
		"activeCam": active_cam_key,
		"slotCams": slot_keys,
		"ball": {
			"x": snappedf(ball_pos.x, 0.001),
			"y": snappedf(ball_pos.y, 0.001),
			"z": snappedf(ball_pos.z, 0.001),
			"velKmh": snappedf(vel_kmh, 0.1),
			"rearEdgeCm": snappedf(rear_edge_cm, 0.1),
			"pct": snappedf(cur_pct, 0.1),
			"maxPct": snappedf(max_penetration_pct, 0.1)
		},
		"goalkeeper": {
			"x": snappedf(goalkeeper.gk_pos.x, 0.01),
			"z": snappedf(goalkeeper.gk_pos.z, 0.01),
			"anim": str(goalkeeper.current_anim),
			"difficulty": str(goalkeeper.difficulty),
			"saved": saved_by_keeper
		},
		"match": {
			"kickerTeam": str(kt.get("short", "LOC")),
			"gkTeam": str(gt.get("short", "VIS")),
			"scoreGoals": score_goals,
			"scoreSaves": score_saves,
			"matchSeconds": int(match_seconds),
			"goalDeclared": goal_declared,
			"watchState": watch_state,
			"outcome": outcome_detail
		},
		"overlays": {
			"laser": show_laser,
			"hawkeye": show_hawkeye,
			"autoReplay": auto_replay
		},
		"replay": {
			"available": not replay_frames.is_empty(),
			"playing": replay_playing,
			"index": snappedf(replay_index, 0.05),
			"totalFrames": replay_frames.size(),
			"criticalFrame": critical_frame_idx,
			"speed": replay_speed
		}
	}

func handle_remote_var_command(cmd: Dictionary) -> void:
	var action: String = str(cmd.get("action", ""))
	match action:
		"replay_play":
			if replay_frames.is_empty():
				return
			if mode != "replay":
				start_replay_playback()
			else:
				replay_playing = true
				if btn_replay_play: btn_replay_play.text = "⏸ Pausar"
		"replay_pause":
			if mode == "replay":
				replay_playing = false
				if btn_replay_play: btn_replay_play.text = "▶ Reproducir"
		"replay_toggle":
			if replay_frames.is_empty():
				return
			if mode != "replay":
				start_replay_playback()
			else:
				replay_playing = not replay_playing
				if btn_replay_play:
					btn_replay_play.text = "⏸ Pausar" if replay_playing else "▶ Reproducir"
		"replay_seek":
			if replay_frames.is_empty():
				return
			if mode != "replay":
				start_replay_playback()
			replay_playing = false
			if btn_replay_play: btn_replay_play.text = "▶ Reproducir"
			replay_index = clampf(float(cmd.get("frame", 0.0)), 0.0, float(max(0, replay_frames.size() - 1)))
			apply_replay_frame(replay_index)
		"replay_step":
			if replay_frames.is_empty():
				return
			if mode != "replay":
				start_replay_playback()
			replay_playing = false
			if btn_replay_play: btn_replay_play.text = "▶ Reproducir"
			var delta: float = float(cmd.get("delta", 1.0))
			replay_index = clampf(replay_index + delta, 0.0, float(max(0, replay_frames.size() - 1)))
			apply_replay_frame(replay_index)
		"replay_critical":
			if replay_frames.is_empty():
				return
			if mode != "replay":
				start_replay_playback()
			replay_playing = false
			if btn_replay_play: btn_replay_play.text = "▶ Reproducir"
			replay_index = float(clampi(critical_frame_idx, 0, max(0, replay_frames.size() - 1)))
			apply_replay_frame(replay_index)
		"replay_speed":
			replay_speed = clampf(float(cmd.get("speed", 0.25)), 0.05, 2.0)
		"replay_exit", "reset_ready":
			if menu_overlay and menu_overlay.visible:
				_start_match_from_menu()
			else:
				_reset_to_ready_position()
		"toggle_laser":
			show_laser = not show_laser if not cmd.has("value") else bool(cmd.get("value"))
		"toggle_hawkeye":
			show_hawkeye = not show_hawkeye if not cmd.has("value") else bool(cmd.get("value"))
		"set_main_cam":
			var ck: String = str(cmd.get("cam", "main"))
			set_camera_mode(ck)
		"drone_orbit":
			orbit_theta += float(cmd.get("dTheta", 0.0))
			orbit_phi = clampf(orbit_phi + float(cmd.get("dPhi", 0.0)), 0.18, PI * 0.48)
			orbit_radius = clampf(orbit_radius + float(cmd.get("dRadius", 0.0)), 2.5, 20.0)
		"run_preset":
			if menu_overlay and menu_overlay.visible:
				_start_match_from_menu()
			var preset_name: String = str(cmd.get("preset", "top_corner_goal"))
			run_scenario_preset(preset_name)
		"set_control_mode":
			if menu_overlay and menu_overlay.visible:
				_start_match_from_menu()
			var cm: String = str(cmd.get("mode", "mouse_arrow"))
			set_control_mode(cm)
			if cm == "two_bars" and bool(cmd.get("start_osc", false)):
				_advance_two_bar_oscillator()
		"toggle_drawer":
			if menu_overlay and menu_overlay.visible:
				_start_match_from_menu()
			if drawer_panel:
				drawer_panel.visible = bool(cmd.get("open", not drawer_panel.visible))
		"show_menu":
			if bool(cmd.get("open", true)):
				_show_start_menu()
			else:
				_start_match_from_menu()
		"preview_charge_arrow":
			if menu_overlay and menu_overlay.visible:
				_start_match_from_menu()
			set_control_mode("mouse_arrow")
			shot_x = float(cmd.get("x", -0.78))
			shot_y = float(cmd.get("y", 0.82))
			shot_power = float(cmd.get("power", 0.84))
			shot_curve = float(cmd.get("curve", -0.68))
			_sync_sliders()
			mouse_charging = false
			if lbl_mode_chip:
				var c_pct: int = int(round(shot_curve * 100.0))
				var c_dir: String = "COMBA IZQ ↶" if c_pct < -6 else ("COMBA DER ↷" if c_pct > 6 else "RECTO")
				lbl_mode_chip.text = "⚡ POTENCIA: %d%%   |   🌀 EFECTO: %+d%% (%s)" % [int(round(shot_power * 100.0)), c_pct, c_dir]
				lbl_mode_chip.modulate = Color("#facc15")
			stadium.update_charge_arrow_3d(true, ball_pos, shot_x * GOAL_HALF_WIDTH, maxf(BALL_RADIUS, shot_y * GOAL_HEIGHT), shot_power, shot_curve)
		"capture_screenshot":
			var out_path: String = str(cmd.get("path", ""))
			if out_path != "":
				_capture_viewport_png(out_path)
		"load_history_shot":
			if menu_overlay and menu_overlay.visible:
				_start_match_from_menu()
			var shot_data = cmd.get("shot", null)
			if typeof(shot_data) == TYPE_DICTIONARY and not shot_data.is_empty():
				goal_declared = bool(shot_data.get("fueGol", false))
				outcome_detail = str(shot_data.get("resultadoDetalle", "REPLAY HISTÓRICO"))
				start_replay_playback(shot_data)
			elif cmd.has("id"):
				var target_id: String = str(cmd.get("id", ""))
				for s in _last_history_shots:
					if str(s.get("id", "")) == target_id:
						goal_declared = bool(s.get("fueGol", false))
						outcome_detail = str(s.get("resultadoDetalle", "REPLAY HISTÓRICO"))
						start_replay_playback(s)
						break

func _capture_viewport_png(out_path: String) -> void:
	await RenderingServer.frame_post_draw
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var img: Image = vp.get_texture().get_image()
	if img != null and not img.is_empty():
		var dir_path: String = out_path.get_base_dir()
		if dir_path != "":
			DirAccess.make_dir_recursive_absolute(dir_path)
		img.save_png(out_path)


