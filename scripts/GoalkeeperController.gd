extends Node3D
class_name GoalkeeperController

const GOAL_HALF_WIDTH: float = 3.66
const GOAL_HEIGHT: float = 2.44
const GOAL_LINE_Z: float = 0.0

const DIFFICULTY_PROFILES: Dictionary = {
	"rookie": {
		"label": "1. Principiante (Reflejos Lentos • 25%)",
		"reaction_delay": 0.15,
		"wrong_side_chance": 0.38,
		"error_x": 1.65,
		"error_y": 0.55,
		"curve_read": 0.0,
		"speed_mult": 0.68,
		"glove_radius": 0.21,
		"body_mult": 0.90,
		"live_track_rate": 0.0
	},
	"normal": {
		"label": "2. Normal (Reacción Humana • 50%)",
		"reaction_delay": 0.065,
		"wrong_side_chance": 0.16,
		"error_x": 0.68,
		"error_y": 0.28,
		"curve_read": 0.30,
		"speed_mult": 0.95,
		"glove_radius": 0.25,
		"body_mult": 1.0,
		"live_track_rate": 1.8
	},
	"pro": {
		"label": "3. Difícil (Internacional • 75%)",
		"reaction_delay": 0.025,
		"wrong_side_chance": 0.05,
		"error_x": 0.24,
		"error_y": 0.12,
		"curve_read": 0.78,
		"speed_mult": 1.16,
		"glove_radius": 0.30,
		"body_mult": 1.08,
		"live_track_rate": 4.8
	},
	"elite": {
		"label": "4. Modo Dibu Martínez ⭐ (Élite • 95%)",
		"reaction_delay": 0.0,
		"wrong_side_chance": 0.0,
		"error_x": 0.03,
		"error_y": 0.03,
		"curve_read": 1.0,
		"speed_mult": 1.42,
		"glove_radius": 0.38,
		"body_mult": 1.20,
		"live_track_rate": 11.5
	},
	"line_drama": {
		"label": "5. Polémica VAR (Atajada en la Línea)",
		"reaction_delay": 0.0,
		"wrong_side_chance": 0.0,
		"error_x": 0.05,
		"error_y": 0.05,
		"curve_read": 1.0,
		"speed_mult": 1.32,
		"glove_radius": 0.34,
		"body_mult": 1.12,
		"live_track_rate": 8.5
	}
}

var root: Node3D
var pelvis: Node3D
var abdomen: Node3D
var torso: Node3D
var neck: Node3D
var head: Node3D
var left_shoulder: Node3D
var right_shoulder: Node3D
var left_forearm: Node3D
var right_forearm: Node3D
var left_wrist: Node3D
var right_wrist: Node3D
var left_glove: Node3D
var right_glove: Node3D
var left_hip: Node3D
var right_hip: Node3D
var left_calf: Node3D
var right_calf: Node3D
var left_ankle: Node3D
var right_ankle: Node3D

# Materiales dinámicos por equipo
var kit_mat: StandardMaterial3D
var shorts_mat: StandardMaterial3D
var sock_mat: StandardMaterial3D
var glove_mat: StandardMaterial3D
var num_front_lbl: Label3D
var num_back_lbl: Label3D

var difficulty: String = "elite"
var current_anim: String = "IdleAlert"
var anim_time: float = 0.0
var anim_duration: float = 0.85
var reaction_delay: float = 0.0
var reacting: bool = false
var guessed_wrong_side: bool = false
var gk_pos: Vector3 = Vector3(0.0, 0.0, 0.22)
var dive_start_x: float = 0.0
var target_x: float = 0.0
var target_y: float = 1.1

func _make_mat(col: Color, rough: float = 0.45, metal: float = 0.05, tex_path: String = "") -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = col
	if tex_path != "":
		var abs_path: String = ProjectSettings.globalize_path(tex_path)
		if FileAccess.file_exists(abs_path):
			var img: Image = Image.load_from_file(abs_path)
			if img and not img.is_empty():
				img.generate_mipmaps()
				m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = rough
	m.metallic = metal
	return m

func build_articulated_goalkeeper() -> void:
	name = "ArticulatedGoalkeeper"
	root = Node3D.new()
	root.name = "GKRoot"
	add_child(root)

	pelvis = Node3D.new()
	abdomen = Node3D.new()
	torso = Node3D.new()
	neck = Node3D.new()
	head = Node3D.new()
	left_shoulder = Node3D.new()
	right_shoulder = Node3D.new()
	left_forearm = Node3D.new()
	right_forearm = Node3D.new()
	left_wrist = Node3D.new()
	right_wrist = Node3D.new()
	left_glove = Node3D.new()
	right_glove = Node3D.new()
	left_hip = Node3D.new()
	right_hip = Node3D.new()
	left_calf = Node3D.new()
	right_calf = Node3D.new()
	left_ankle = Node3D.new()
	right_ankle = Node3D.new()

	kit_mat = _make_mat(Color("#059669"), 0.42, 0.06, "res://assets/textures/kit.png")
	shorts_mat = _make_mat(Color("#0b1324"), 0.55, 0.05)
	sock_mat = _make_mat(Color("#065f46"), 0.55, 0.02, "res://assets/textures/Socks.png")
	var gold_mat: StandardMaterial3D = _make_mat(Color("#facc15"), 0.30, 0.35)
	var skin_mat: StandardMaterial3D = _make_mat(Color("#dfa27e"), 0.45, 0.02)
	var hair_mat: StandardMaterial3D = _make_mat(Color("#191411"), 0.78, 0.05)
	var beard_mat: StandardMaterial3D = _make_mat(Color("#241d18"), 0.85, 0.02)
	glove_mat = _make_mat(Color("#ff5a1f"), 0.28, 0.12, "res://assets/textures/gloves.png")
	var palm_mat: StandardMaterial3D = _make_mat(Color("#f8fafc"), 0.35)
	var boot_mat: StandardMaterial3D = _make_mat(Color("#38bdf8"), 0.25, 0.35, "res://assets/textures/boots.png")

	pelvis.position = Vector3(0, 0.92, 0)
	root.add_child(pelvis)
	_add_capsule(pelvis, Vector3(0, 0, 0), 0.165, 0.28, shorts_mat, Vector3(1.18, 1.0, 0.82))

	abdomen.position = Vector3(0, 0.11, 0)
	pelvis.add_child(abdomen)
	_add_capsule(abdomen, Vector3(0, 0.11, 0), 0.16, 0.28, kit_mat, Vector3(1.15, 1.0, 0.76))

	torso.position = Vector3(0, 0.19, 0)
	abdomen.add_child(torso)
	_add_capsule(torso, Vector3(0, 0.18, 0), 0.195, 0.42, kit_mat, Vector3(1.22, 1.0, 0.76))

	num_front_lbl = Label3D.new()
	num_front_lbl.text = "23"
	num_front_lbl.font_size = 44
	num_front_lbl.modulate = Color("#facc15")
	num_front_lbl.position = Vector3(0, 0.19, 0.155)
	torso.add_child(num_front_lbl)

	num_back_lbl = Label3D.new()
	num_back_lbl.text = "D. MARTÍNEZ\n23"
	num_back_lbl.font_size = 28
	num_back_lbl.modulate = Color("#facc15")
	num_back_lbl.rotation_degrees = Vector3(0, 180, 0)
	num_back_lbl.position = Vector3(0, 0.22, -0.155)
	torso.add_child(num_back_lbl)

	neck.position = Vector3(0, 0.37, 0)
	torso.add_child(neck)
	_add_cylinder(neck, Vector3(0, 0.05, 0), 0.068, 0.075, 0.11, skin_mat)

	head.position = Vector3(0, 0.09, 0)
	neck.add_child(head)
	_add_sphere(head, Vector3(0, 0.12, 0), 0.118, skin_mat, Vector3(0.92, 1.05, 1.02))
	_add_sphere(head, Vector3(0, 0.088, 0.012), 0.114, beard_mat, Vector3(0.91, 0.75, 1.02))
	_add_sphere(head, Vector3(0, 0.095, 0.018), 0.108, skin_mat, Vector3(0.84, 0.65, 1.01))
	_add_sphere(head, Vector3(0, 0.112, 0.118), 0.014, skin_mat, Vector3(0.85, 1.45, 1.1))

	var eye_white: StandardMaterial3D = _make_mat(Color("#f8fafc"), 0.15)
	var iris_mat: StandardMaterial3D = _make_mat(Color("#5c3a21"), 0.2)
	var pupil_mat: StandardMaterial3D = _make_mat(Color("#05070b"), 0.1)
	var eye_xs: Array[float] = [-0.042, 0.042]
	for sx in eye_xs:
		_add_sphere(head, Vector3(sx, 0.132, 0.108), 0.016, eye_white, Vector3(1.15, 0.82, 0.75))
		_add_sphere(head, Vector3(sx, 0.132, 0.117), 0.0085, iris_mat, Vector3(1.0, 1.0, 0.4))
		_add_sphere(head, Vector3(sx, 0.132, 0.120), 0.0045, pupil_mat, Vector3(1.0, 1.0, 0.4))
		_add_sphere(head, Vector3(sx, 0.152, 0.110), 0.016, hair_mat, Vector3(1.35, 0.32, 0.45))

	_add_sphere(head, Vector3(0, 0.145, -0.006), 0.121, hair_mat, Vector3(0.93, 0.92, 1.04))
	var hair_xs: Array[float] = [-0.03, 0.0, 0.03]
	for hx in hair_xs:
		_add_sphere(head, Vector3(hx, 0.225, 0.03), 0.042, hair_mat, Vector3(1.1, 0.58, 1.4))

	# CORRECCIÓN ANATÓMICA GODOT 4 (mirando hacia +Z):
	# Brazo/Pierna IZQUIERDOS están en +X (+0.285 / +0.128)
	# Brazo/Pierna DERECHOS están en -X (-0.285 / -0.128)
	_build_arm(true, kit_mat, skin_mat, gold_mat, glove_mat, palm_mat)
	_build_arm(false, kit_mat, skin_mat, gold_mat, glove_mat, palm_mat)
	_build_leg(true, shorts_mat, skin_mat, sock_mat, gold_mat, boot_mat)
	_build_leg(false, shorts_mat, skin_mat, sock_mat, gold_mat, boot_mat)

func apply_team_kit(team: Dictionary) -> void:
	if kit_mat: kit_mat.albedo_color = team.get("gk_shirt", Color("#059669"))
	if shorts_mat: shorts_mat.albedo_color = team.get("gk_shorts", Color("#0b1324"))
	if sock_mat: sock_mat.albedo_color = team.get("gk_shirt", Color("#065f46"))
	if glove_mat: glove_mat.albedo_color = team.get("gk_gloves", Color("#ff5a1f"))
	var gnum: String = str(team.get("gk_num", "1"))
	var gname: String = str(team.get("gk_name", "ARQUERO"))
	if num_front_lbl: num_front_lbl.text = gnum
	if num_back_lbl: num_back_lbl.text = "%s\n%s" % [gname, gnum]

func _build_arm(is_left: bool, k_mat: Material, skin_mat: Material, gold_mat: Material, g_mat: Material, palm_mat: Material) -> void:
	var s: float = 1.0 if is_left else -1.0 # +X = Izquierdo del arquero, -X = Derecho del arquero
	var shoulder: Node3D = left_shoulder if is_left else right_shoulder
	var forearm: Node3D = left_forearm if is_left else right_forearm
	var wrist: Node3D = left_wrist if is_left else right_wrist
	var glove: Node3D = left_glove if is_left else right_glove

	shoulder.position = Vector3(s * 0.285, 0.315, 0)
	torso.add_child(shoulder)
	_add_sphere(shoulder, Vector3.ZERO, 0.082, k_mat)
	_add_cylinder(shoulder, Vector3(0, -0.14, 0), 0.068, 0.056, 0.28, k_mat)
	if is_left:
		_add_cylinder(shoulder, Vector3(0, -0.14, 0), 0.071, 0.070, 0.055, gold_mat)

	forearm.position = Vector3(0, -0.28, 0)
	shoulder.add_child(forearm)
	_add_sphere(forearm, Vector3.ZERO, 0.054, skin_mat)
	_add_cylinder(forearm, Vector3(0, -0.125, 0), 0.054, 0.043, 0.25, skin_mat)

	wrist.position = Vector3(0, -0.25, 0)
	forearm.add_child(wrist)
	glove.position = Vector3(0, -0.085, 0.01)
	wrist.add_child(glove)
	_add_sphere(glove, Vector3(0, 0, -0.005), 0.072, g_mat, Vector3(0.95, 1.15, 0.45))
	_add_sphere(glove, Vector3(0, 0, 0.015), 0.068, palm_mat, Vector3(0.92, 1.1, 0.35))

func _build_leg(is_left: bool, sh_mat: Material, skin_mat: Material, sk_mat: Material, gold_mat: Material, boot_mat: Material) -> void:
	var s: float = 1.0 if is_left else -1.0 # +X = Pierna izquierda, -X = Pierna derecha
	var hip: Node3D = left_hip if is_left else right_hip
	var calf: Node3D = left_calf if is_left else right_calf
	var ankle: Node3D = left_ankle if is_left else right_ankle

	hip.position = Vector3(s * 0.128, -0.06, 0)
	pelvis.add_child(hip)
	_add_cylinder(hip, Vector3(0, -0.12, 0), 0.098, 0.088, 0.24, sh_mat)
	_add_cylinder(hip, Vector3(0, -0.32, 0), 0.084, 0.068, 0.22, skin_mat)

	calf.position = Vector3(0, -0.43, 0)
	hip.add_child(calf)
	_add_sphere(calf, Vector3.ZERO, 0.065, skin_mat)
	_add_cylinder(calf, Vector3(0, -0.20, 0), 0.068, 0.046, 0.40, sk_mat)

	ankle.position = Vector3(0, -0.41, 0)
	calf.add_child(ankle)
	_add_capsule(ankle, Vector3(0, -0.04, 0.05), 0.048, 0.22, boot_mat, Vector3(1.0, 0.75, 1.0), Vector3(90, 0, 0))
	_add_cylinder(ankle, Vector3(0, -0.075, 0.05), 0.04, 0.04, 0.015, gold_mat)

func _add_sphere(parent: Node3D, pos: Vector3, radius: float, mat: Material, sc: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var m: MeshInstance3D = MeshInstance3D.new()
	var s: SphereMesh = SphereMesh.new()
	s.radius = radius; s.height = radius * 2.0
	m.mesh = s; m.material_override = mat; m.position = pos; m.scale = sc
	parent.add_child(m)
	return m

func _add_cylinder(parent: Node3D, pos: Vector3, top_r: float, bot_r: float, h: float, mat: Material) -> MeshInstance3D:
	var m: MeshInstance3D = MeshInstance3D.new()
	var c: CylinderMesh = CylinderMesh.new()
	c.top_radius = top_r; c.bottom_radius = bot_r; c.height = h
	m.mesh = c; m.material_override = mat; m.position = pos
	parent.add_child(m)
	return m

func _add_capsule(parent: Node3D, pos: Vector3, r: float, h: float, mat: Material, sc: Vector3 = Vector3.ONE, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m: MeshInstance3D = MeshInstance3D.new()
	var c: CapsuleMesh = CapsuleMesh.new()
	c.radius = r; c.height = h
	m.mesh = c; m.material_override = mat; m.position = pos; m.scale = sc; m.rotation_degrees = rot_deg
	parent.add_child(m)
	return m

# Restricciones anatómicas humanas estrictas: impide codos hacia atrás, rodillas hacia adelante o brazos cruzando el torso
func _clamp_human_joints() -> void:
	# Hombros: Izquierdo (+X) abduce con Z >= 0; Derecho (-X) abduce con Z <= 0
	left_shoulder.rotation.x = clampf(left_shoulder.rotation.x, -2.65, 0.50)
	left_shoulder.rotation.y = clampf(left_shoulder.rotation.y, -0.45, 0.55)
	left_shoulder.rotation.z = clampf(left_shoulder.rotation.z, 0.02, 2.38)

	right_shoulder.rotation.x = clampf(right_shoulder.rotation.x, -2.65, 0.50)
	right_shoulder.rotation.y = clampf(right_shoulder.rotation.y, -0.55, 0.45)
	right_shoulder.rotation.z = clampf(right_shoulder.rotation.z, -2.38, -0.02)

	# Codos: SOLO bisagra natural hacia adelante (-2.15 a -0.04 rad), cero hiperextensión ni torsión Y/Z
	left_forearm.rotation.x = clampf(left_forearm.rotation.x, -2.15, -0.04)
	left_forearm.rotation.y = 0.0
	left_forearm.rotation.z = 0.0

	right_forearm.rotation.x = clampf(right_forearm.rotation.x, -2.15, -0.04)
	right_forearm.rotation.y = 0.0
	right_forearm.rotation.z = 0.0

	# Caderas: flexión frontal natural y apertura lateral máxima 30° (sin dislocarse ni cruzarse)
	left_hip.rotation.x = clampf(left_hip.rotation.x, -1.45, 0.32)
	left_hip.rotation.y = 0.0
	left_hip.rotation.z = clampf(left_hip.rotation.z, -0.06, 0.48)

	right_hip.rotation.x = clampf(right_hip.rotation.x, -1.45, 0.32)
	right_hip.rotation.y = 0.0
	right_hip.rotation.z = clampf(right_hip.rotation.z, -0.48, 0.06)

	# Rodillas: SOLO flexión natural hacia atrás (+0.05 a +2.05 rad), jamás hacia adelante
	left_calf.rotation.x = clampf(left_calf.rotation.x, 0.05, 2.05)
	left_calf.rotation.y = 0.0
	left_calf.rotation.z = 0.0

	right_calf.rotation.x = clampf(right_calf.rotation.x, 0.05, 2.05)
	right_calf.rotation.y = 0.0
	right_calf.rotation.z = 0.0

	# Cabeza y cuello dentro de rango humano
	head.rotation.x = clampf(head.rotation.x, -0.42, 0.35)
	head.rotation.y = clampf(head.rotation.y, -0.72, 0.72)
	head.rotation.z = clampf(head.rotation.z, -0.35, 0.35)

func enforce_ground_clearance() -> void:
	var nodes: Array[Node3D] = [left_ankle, right_ankle, left_calf, right_calf, left_hip, right_hip, pelvis, torso, head, left_forearm, right_forearm, left_glove, right_glove]
	var min_hs: Array[float] = [0.095, 0.095, 0.075, 0.075, 0.090, 0.090, 0.145, 0.175, 0.150, 0.068, 0.068, 0.065, 0.065]
	var max_penetration: float = 0.0
	for i in range(nodes.size()):
		var n: Node3D = nodes[i]
		if n and n.is_inside_tree():
			var wy: float = n.global_position.y
			var shortage: float = min_hs[i] - wy
			if shortage > max_penetration:
				max_penetration = shortage
	if max_penetration > 0.0:
		root.global_position.y += max_penetration

func apply_animation_pose(anim_name: String, t_norm: float, root_pos: Vector3, ball_pos: Vector3, saved_by_keeper: bool = false, is_live_idle: bool = true) -> void:
	root.position = root_pos
	root.rotation = Vector3.ZERO
	pelvis.rotation = Vector3.ZERO
	abdomen.rotation = Vector3.ZERO
	torso.rotation = Vector3(0.12, 0, 0)
	neck.rotation = Vector3.ZERO
	head.rotation = Vector3(-0.08, 0, 0)

	var dx_ball: float = ball_pos.x - root_pos.x
	var dz_ball: float = maxf(0.8, ball_pos.z - root_pos.z)
	var yaw_look: float = clampf(atan2(dx_ball, dz_ball) * 0.65, -0.55, 0.55)

	if anim_name == "IdleAlert":
		var is_dibu: bool = (difficulty == "elite" and is_live_idle)
		var bounce: float = sin(t_norm * (8.2 if is_dibu else 6.8)) * (0.045 if is_dibu else 0.035)
		var sway: float = sin(t_norm * (4.1 if is_dibu else 3.4)) * (0.18 if is_dibu else 0.075)
		pelvis.position = Vector3(sway, 0.89 + bounce, 0)
		abdomen.rotation = Vector3(0.10, 0, -sway * 0.22)

		if is_dibu:
			# Juegos mentales del Dibu Martínez con hombros y codos 100% anatómicos
			var shimmy: float = sin(t_norm * 10.5) * 0.12
			var point_cycle: float = sin(t_norm * 2.2)
			torso.rotation = Vector3(0.14, yaw_look * 0.35 + shimmy * 0.3, shimmy)
			head.rotation = Vector3(-0.14, yaw_look, -shimmy * 0.4)
			if point_cycle > 0.38:
				# Señala el palo izquierdo (+X) con el brazo izquierdo extendido
				left_shoulder.rotation = Vector3(-1.15, 0.0, 0.88)
				left_forearm.rotation = Vector3(-0.18, 0, 0)
				right_shoulder.rotation = Vector3(-0.62, 0.0, -0.42)
				right_forearm.rotation = Vector3(-0.92, 0, 0)
			else:
				# Guardia ancha intimidante con balanceo de hombros
				left_shoulder.rotation = Vector3(-0.72 + shimmy, 0.0, 0.52)
				left_forearm.rotation = Vector3(-0.82, 0, 0)
				right_shoulder.rotation = Vector3(-0.72 - shimmy, 0.0, -0.52)
				right_forearm.rotation = Vector3(-0.82, 0, 0)
		else:
			var glove_pulse: float = cos(t_norm * 6.8) * 0.055
			torso.rotation = Vector3(0.18, yaw_look * 0.3, -sway * 0.18)
			head.rotation = Vector3(-0.18, yaw_look, 0)
			left_shoulder.rotation = Vector3(-0.68 + glove_pulse, 0.0, 0.38)
			left_forearm.rotation = Vector3(-0.92, 0, 0)
			right_shoulder.rotation = Vector3(-0.68 + glove_pulse, 0.0, -0.38)
			right_forearm.rotation = Vector3(-0.92, 0, 0)

		var knee_flex: float = 0.52 - bounce * 1.4
		left_hip.rotation = Vector3(-0.32 + bounce, 0, 0.10)
		left_calf.rotation = Vector3(knee_flex, 0, 0)
		right_hip.rotation = Vector3(-0.32 + bounce, 0, -0.10)
		right_calf.rotation = Vector3(knee_flex, 0, 0)

	elif anim_name == "SideStep":
		var p: float = clampf(t_norm, 0.0, 1.0)
		var cycle: float = sin(p * PI * 3.0)
		var hop: float = absf(cycle) * 0.065
		pelvis.position = Vector3(0, 0.88 + hop, 0.06)
		abdomen.rotation = Vector3(0.12, cycle * 0.08, 0)
		torso.rotation = Vector3(0.16, yaw_look * 0.35, -cycle * 0.05)
		head.rotation = Vector3(-0.16, yaw_look, 0)
		var arm_pitch: float = lerpf(-0.85, -1.55, clampf(target_y / 1.8, 0.0, 1.0))
		left_shoulder.rotation = Vector3(arm_pitch, 0.0, 0.25)
		left_forearm.rotation = Vector3(-0.62, 0, 0)
		right_shoulder.rotation = Vector3(arm_pitch, 0.0, -0.25)
		right_forearm.rotation = Vector3(-0.62, 0, 0)
		left_hip.rotation = Vector3(-0.28 + cycle * 0.20, 0, 0.14)
		left_calf.rotation = Vector3(0.48 + maxf(0.0, -cycle) * 0.25, 0, 0)
		right_hip.rotation = Vector3(-0.28 - cycle * 0.20, 0, -0.14)
		right_calf.rotation = Vector3(0.48 + maxf(0.0, cycle) * 0.25, 0, 0)

	elif anim_name == "PunchHighCenter":
		var p: float = clampf(t_norm, 0.0, 1.0)
		var jump_arc: float = sin((p / 0.68) * PI) * 0.82 if p < 0.68 else 0.0
		var reach_t: float = sin((p / 0.55) * PI * 0.5) if p < 0.55 else maxf(0.0, cos(((p - 0.55) / 0.45) * PI * 0.5))
		var land_crouch: float = sin(((p - 0.68) / 0.32) * PI) * 0.14 if p >= 0.68 else 0.0
		pelvis.position = Vector3(0, 0.90 + jump_arc - land_crouch, reach_t * 0.10)
		abdomen.rotation = Vector3(-0.08 * reach_t + land_crouch * 0.4, 0, 0)
		torso.rotation = Vector3(-0.06 * reach_t + land_crouch * 0.3, 0, 0)
		head.rotation = Vector3(-0.32 * reach_t, yaw_look * 0.4, 0)
		# Brazos elevados limpiamente hacia arriba al frente (-2.45 rad en X) con ligera abducción natural
		left_shoulder.rotation = Vector3(lerpf(-0.65, -2.45, reach_t), 0.0, lerpf(0.35, 0.28, reach_t))
		left_forearm.rotation = Vector3(lerpf(-0.85, -0.18, reach_t), 0, 0)
		right_shoulder.rotation = Vector3(lerpf(-0.65, -2.45, reach_t), 0.0, lerpf(-0.35, -0.28, reach_t))
		right_forearm.rotation = Vector3(lerpf(-0.85, -0.18, reach_t), 0, 0)
		# Rodilla derecha arriba de protección en salto + aterrizaje amortiguado
		right_hip.rotation = Vector3(lerpf(-0.32, -1.05, reach_t), 0, -0.08)
		right_calf.rotation = Vector3(lerpf(0.50, 1.35, reach_t), 0, 0)
		left_hip.rotation = Vector3(lerpf(-0.32, -0.18, reach_t), 0, 0.08)
		left_calf.rotation = Vector3(lerpf(0.50, 0.25, reach_t), 0, 0)

	else:
		# Vuelo lateral anatómico (1. Vuelo e Intercepción -> 2. Amortiguación -> 3. Reincorporación)
		var p: float = clampf(t_norm, 0.0, 1.0)
		var is_left_keeper: bool = anim_name.contains("Left") or (anim_name == "SaveOnLine" and target_x > 0.0)
		# En Godot 4 (mirando +Z): rotar root.z NEGATIVO inclina la cabeza hacia +X (Izquierda del arquero)
		# Rotar root.z POSITIVO inclina la cabeza hacia -X (Derecha del arquero)
		var dir: float = -1.0 if is_left_keeper else 1.0
		var is_high: bool = anim_name.contains("High")
		var is_low: bool = anim_name.contains("Low")

		var reach_env: float = sin((p / 0.45) * PI * 0.5) if p <= 0.45 else maxf(0.0, cos(((p - 0.45) / 0.55) * PI * 0.5))
		var cushion_phase: float = sin(minf(1.0, (p - 0.42) / 0.36) * PI) if p > 0.42 else 0.0
		var recovery_phase: float = sin(((p - 0.70) / 0.30) * PI * 0.5) if p > 0.70 else 0.0

		var apex_y: float = 1.45 if is_high else (0.68 if is_low else 1.10)
		var hip_y: float = 0.88
		if p < 0.42:
			hip_y = lerpf(0.88, apex_y, sin((p / 0.42) * PI * 0.5))
		elif p < 0.74:
			var dt_down: float = (p - 0.42) / 0.32
			hip_y = lerpf(apex_y, 0.50, dt_down * dt_down)
		else:
			hip_y = lerpf(0.50, 0.80, sin(((p - 0.74) / 0.26) * PI * 0.5))

		# Inclinación natural humana (máx ~60°)
		var max_tilt: float = 1.05 if is_low else (0.88 if is_high else 0.98)
		var active_tilt: float = max_tilt * reach_env + 0.50 * cushion_phase * (1.0 - recovery_phase * 0.85)
		root.rotation.z = dir * active_tilt

		var fwd_z: float = 0.0 if anim_name == "SaveOnLine" else (reach_env * 0.14 + recovery_phase * 0.10)
		pelvis.position = Vector3(0, hip_y, fwd_z)

		abdomen.rotation = Vector3(0.06 + recovery_phase * 0.10, -dir * 0.14 * reach_env, 0.0)
		torso.rotation = Vector3(0.08 + recovery_phase * 0.08, -dir * 0.12 * reach_env, 0.0)
		head.rotation = Vector3(-0.18 * reach_env - 0.10 * recovery_phase, yaw_look * 0.5, -dir * active_tilt * 0.32)

		var celebrate: bool = saved_by_keeper and recovery_phase > 0.25
		if celebrate:
			var pump: float = sin(recovery_phase * PI * 2.0) * 0.16
			left_shoulder.rotation = Vector3(-1.35 - pump, 0.0, 0.55)
			left_forearm.rotation = Vector3(-1.35, 0, 0)
			right_shoulder.rotation = Vector3(-1.35 + pump, 0.0, -0.55)
			right_forearm.rotation = Vector3(-1.35, 0, 0)
		else:
			# En el vuelo ambos brazos se elevan limpiamente hacia arriba/adelante (-2.40 rad en X) SIN cruzar el torso
			var reach_x: float = lerpf(-0.68, -2.42 if is_high else -2.18, reach_env)
			var land_x: float = -0.82 * cushion_phase - 0.65 * recovery_phase
			var elbow_bend: float = lerpf(-0.85, -0.14, reach_env) - 0.85 * cushion_phase - 0.45 * recovery_phase

			left_shoulder.rotation = Vector3(reach_x + land_x * 0.35, 0.0, lerpf(0.35, 0.42 if is_left_keeper else 0.22, reach_env))
			left_forearm.rotation = Vector3(elbow_bend, 0, 0)
			right_shoulder.rotation = Vector3(reach_x + land_x * 0.35, 0.0, lerpf(-0.35, -0.42 if not is_left_keeper else -0.22, reach_env))
			right_forearm.rotation = Vector3(elbow_bend, 0, 0)

		# Piernas anatómicas en tijera natural de arquero (rodillas SIEMPRE flexionan hacia atrás >= +0.15)
		if is_left_keeper:
			# Pierna inferior izquierda (+X) extendida en impulso y amortigua; derecha (-X) flexiona rodilla arriba
			left_hip.rotation = Vector3(-0.22 * reach_env - 0.52 * cushion_phase - 0.58 * recovery_phase, 0, 0.16)
			left_calf.rotation = Vector3(0.28 * reach_env + 0.92 * cushion_phase + 0.95 * recovery_phase, 0, 0)
			right_hip.rotation = Vector3(-0.72 * reach_env - 0.55 * cushion_phase - 0.40 * recovery_phase, 0, -0.18)
			right_calf.rotation = Vector3(1.08 * reach_env + 0.82 * cushion_phase + 0.55 * recovery_phase, 0, 0)
		else:
			right_hip.rotation = Vector3(-0.22 * reach_env - 0.52 * cushion_phase - 0.58 * recovery_phase, 0, -0.16)
			right_calf.rotation = Vector3(0.28 * reach_env + 0.92 * cushion_phase + 0.95 * recovery_phase, 0, 0)
			left_hip.rotation = Vector3(-0.72 * reach_env - 0.55 * cushion_phase - 0.40 * recovery_phase, 0, 0.18)
			left_calf.rotation = Vector3(1.08 * reach_env + 0.82 * cushion_phase + 0.55 * recovery_phase, 0, 0)

	_clamp_human_joints()
	enforce_ground_clearance()

func trigger_reaction(target_x_world: float, target_y_world: float, est_flight_time: float, spin_y: float) -> void:
	if difficulty == "off":
		gk_pos = Vector3(-5.2, 0.0, 0.5)
		current_anim = "IdleAlert"
		reacting = false
		return

	var profile: Dictionary = DIFFICULTY_PROFILES.get(difficulty, DIFFICULTY_PROFILES["normal"])
	reacting = true
	anim_time = 0.0
	reaction_delay = float(profile["reaction_delay"])
	dive_start_x = gk_pos.x
	anim_duration = clampf((est_flight_time / 0.38) / float(profile["speed_mult"]), 0.72, 1.32)

	if difficulty == "line_drama":
		gk_pos.z = GOAL_LINE_Z - 0.05
	else:
		gk_pos.z = 0.25

	var total_magnus: float = 0.5 * (-spin_y * 0.32) * est_flight_time * est_flight_time
	var uncomp_magnus: float = total_magnus * (1.0 - float(profile["curve_read"]))

	var err_x: float = randf_range(-float(profile["error_x"]), float(profile["error_x"]))
	var err_y: float = randf_range(-float(profile["error_y"]), float(profile["error_y"]))

	guessed_wrong_side = (randf() < float(profile["wrong_side_chance"]) and absf(target_x_world) > 0.45)
	var perceived_x: float = (-target_x_world * randf_range(0.65, 1.0)) if guessed_wrong_side else (target_x_world - uncomp_magnus + err_x)
	var perceived_y: float = clampf(target_y_world + err_y, 0.2, GOAL_HEIGHT + 0.2)

	if difficulty == "line_drama":
		current_anim = "SaveOnLine"
	elif absf(perceived_x) < 0.62:
		current_anim = "PunchHighCenter" if perceived_y > 1.55 else "SideStep"
	elif perceived_x < 0.0:
		current_anim = "DiveLowRight" if perceived_y < 0.82 else ("DiveMidRight" if perceived_y < 1.62 else "JumpHighRight")
	else:
		current_anim = "DiveLowLeft" if perceived_y < 0.82 else ("DiveMidLeft" if perceived_y < 1.62 else "JumpHighLeft")

	var pelvis_target_x: float = perceived_x
	if current_anim.contains("Dive") or current_anim.contains("Jump") or current_anim == "SaveOnLine":
		var side_sign: float = signf(perceived_x)
		var hand_reach: float = 0.78 if current_anim.contains("High") else 0.94
		pelvis_target_x = (perceived_x - side_sign * hand_reach) if absf(perceived_x) > hand_reach else (perceived_x * 0.25)

	target_x = clampf(pelvis_target_x, -GOAL_HALF_WIDTH + 0.45, GOAL_HALF_WIDTH - 0.45)
	target_y = perceived_y

func get_world_colliders() -> Array[Dictionary]:
	if difficulty == "off":
		return []
	var profile: Dictionary = DIFFICULTY_PROFILES.get(difficulty, DIFFICULTY_PROFILES["normal"])
	var g_rad: float = float(profile["glove_radius"])
	var b_mult: float = float(profile["body_mult"])
	return [
		{"center": left_glove.global_position, "radius": g_rad, "part": "Guante Izquierdo"},
		{"center": right_glove.global_position, "radius": g_rad, "part": "Guante Derecho"},
		{"center": left_forearm.global_position, "radius": 0.18 * b_mult, "part": "Brazo Izquierdo"},
		{"center": right_forearm.global_position, "radius": 0.18 * b_mult, "part": "Brazo Derecho"},
		{"center": left_shoulder.global_position, "radius": 0.18 * b_mult, "part": "Hombro Izquierdo"},
		{"center": right_shoulder.global_position, "radius": 0.18 * b_mult, "part": "Hombro Derecho"},
		{"center": torso.global_position + Vector3(0, 0.16, 0), "radius": 0.30 * b_mult, "part": "Torso Arquero"},
		{"center": pelvis.global_position, "radius": 0.25 * b_mult, "part": "Cadera Arquero"},
		{"center": head.global_position + Vector3(0, 0.10, 0), "radius": 0.18 * b_mult, "part": "Cabeza Arquero"}
	]
