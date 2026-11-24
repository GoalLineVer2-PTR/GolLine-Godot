extends Node3D
class_name KickerController

# Jugador Ejecutor 3D Articulado con anatomía humana estricta (Mira hacia -Z, hacia el arco)
# Estados: "ReadyStance" -> "RunUp" -> "KickStrike" -> "Reaction"

var root: Node3D
var pelvis: Node3D
var torso: Node3D
var head: Node3D
var left_shoulder: Node3D
var right_shoulder: Node3D
var left_forearm: Node3D
var right_forearm: Node3D
var left_hip: Node3D
var right_hip: Node3D
var left_calf: Node3D
var right_calf: Node3D

var shirt_mat: StandardMaterial3D
var stripe_mat: StandardMaterial3D
var shorts_mat: StandardMaterial3D
var sock_mat: StandardMaterial3D
var num_back_lbl: Label3D

var anim_state: String = "ReadyStance"
var state_time: float = 0.0
var kicker_pos: Vector3 = Vector3(-0.62, 0.0, 14.0)
var kick_impact_triggered: bool = false
var last_shot_was_goal: bool = false

const START_POS: Vector3 = Vector3(-0.62, 0.0, 14.0)
const STRIKE_POS: Vector3 = Vector3(-0.26, 0.0, 11.24)
const RUNUP_DURATION: float = 0.42

func _make_mat(col: Color, rough: float = 0.48, metal: float = 0.04) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func build_kicker() -> void:
	name = "Kicker3D"
	root = Node3D.new()
	# El ejecutor mira hacia -Z (hacia el arco en Z = 0.0), por lo que rotamos root 180° en Y
	# Así su frente local es +Z igual que el arquero, manteniendo las mismas reglas anatómicas exactas.
	root.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	root.position = START_POS
	add_child(root)

	shirt_mat = _make_mat(Color("#38bdf8"), 0.44, 0.05)
	stripe_mat = _make_mat(Color("#ffffff"), 0.42, 0.05)
	shorts_mat = _make_mat(Color("#f8fafc"), 0.55)
	sock_mat = _make_mat(Color("#f8fafc"), 0.55)
	var skin_mat: StandardMaterial3D = _make_mat(Color("#d99b76"), 0.46)
	var hair_mat: StandardMaterial3D = _make_mat(Color("#1a1411"), 0.78)
	var boot_mat: StandardMaterial3D = _make_mat(Color("#f97316"), 0.24, 0.32)

	pelvis = Node3D.new()
	pelvis.position = Vector3(0, 0.90, 0)
	root.add_child(pelvis)
	_add_capsule(pelvis, Vector3.ZERO, 0.155, 0.25, shorts_mat, Vector3(1.12, 1.0, 0.80))

	torso = Node3D.new()
	torso.position = Vector3(0, 0.14, 0)
	pelvis.add_child(torso)
	_add_capsule(torso, Vector3(0, 0.22, 0), 0.18, 0.46, shirt_mat, Vector3(1.18, 1.0, 0.74))
	# Franja pectoral / dorsal del equipo
	_add_box(torso, Vector3(0, 0.22, 0.0), Vector3(0.43, 0.13, 0.28), stripe_mat)

	# Dorsal #10 en la espalda (visible desde la cámara del ejecutor)
	num_back_lbl = Label3D.new()
	num_back_lbl.text = "MESSI\n10"
	num_back_lbl.font_size = 34
	num_back_lbl.outline_size = 8
	num_back_lbl.modulate = Color("#facc15")
	num_back_lbl.rotation_degrees = Vector3(0, 180, 0)
	num_back_lbl.position = Vector3(0, 0.24, -0.152)
	torso.add_child(num_back_lbl)

	# Cabeza y pelo
	head = Node3D.new()
	head.position = Vector3(0, 0.48, 0)
	torso.add_child(head)
	_add_cylinder(head, Vector3(0, 0.02, 0), 0.06, 0.066, 0.09, skin_mat)
	_add_sphere(head, Vector3(0, 0.14, 0), 0.112, skin_mat, Vector3(0.92, 1.04, 1.0))
	_add_sphere(head, Vector3(0, 0.165, -0.01), 0.115, hair_mat, Vector3(0.94, 0.88, 1.02))

	# Brazos: en espacio local mirando +Z, IZQUIERDO está en +X (+0.265) y DERECHO en -X (-0.265)
	left_shoulder = Node3D.new()
	left_shoulder.position = Vector3(0.265, 0.39, 0)
	torso.add_child(left_shoulder)
	_add_sphere(left_shoulder, Vector3.ZERO, 0.072, shirt_mat)
	_add_cylinder(left_shoulder, Vector3(0, -0.13, 0), 0.060, 0.050, 0.26, shirt_mat)
	left_forearm = Node3D.new()
	left_forearm.position = Vector3(0, -0.26, 0)
	left_shoulder.add_child(left_forearm)
	_add_cylinder(left_forearm, Vector3(0, -0.125, 0), 0.048, 0.038, 0.25, skin_mat)
	_add_sphere(left_forearm, Vector3(0, -0.26, 0), 0.042, skin_mat)

	right_shoulder = Node3D.new()
	right_shoulder.position = Vector3(-0.265, 0.39, 0)
	torso.add_child(right_shoulder)
	_add_sphere(right_shoulder, Vector3.ZERO, 0.072, shirt_mat)
	_add_cylinder(right_shoulder, Vector3(0, -0.13, 0), 0.060, 0.050, 0.26, shirt_mat)
	right_forearm = Node3D.new()
	right_forearm.position = Vector3(0, -0.26, 0)
	right_shoulder.add_child(right_forearm)
	_add_cylinder(right_forearm, Vector3(0, -0.125, 0), 0.048, 0.038, 0.25, skin_mat)
	_add_sphere(right_forearm, Vector3(0, -0.26, 0), 0.042, skin_mat)

	# Piernas: IZQUIERDA (de apoyo) en +X (+0.12), DERECHA (pateadora) en -X (-0.12)
	left_hip = Node3D.new()
	left_hip.position = Vector3(0.12, -0.06, 0)
	pelvis.add_child(left_hip)
	_add_cylinder(left_hip, Vector3(0, -0.11, 0), 0.092, 0.082, 0.22, shorts_mat)
	_add_cylinder(left_hip, Vector3(0, -0.31, 0), 0.078, 0.064, 0.21, skin_mat)
	left_calf = Node3D.new()
	left_calf.position = Vector3(0, -0.42, 0)
	left_hip.add_child(left_calf)
	_add_cylinder(left_calf, Vector3(0, -0.20, 0), 0.062, 0.044, 0.40, sock_mat)
	_add_capsule(left_calf, Vector3(0, -0.42, 0.05), 0.044, 0.21, boot_mat, Vector3(1.0, 0.72, 1.0), Vector3(90, 0, 0))

	right_hip = Node3D.new()
	right_hip.position = Vector3(-0.12, -0.06, 0)
	pelvis.add_child(right_hip)
	_add_cylinder(right_hip, Vector3(0, -0.11, 0), 0.092, 0.082, 0.22, shorts_mat)
	_add_cylinder(right_hip, Vector3(0, -0.31, 0), 0.078, 0.064, 0.21, skin_mat)
	right_calf = Node3D.new()
	right_calf.position = Vector3(0, -0.42, 0)
	right_hip.add_child(right_calf)
	_add_cylinder(right_calf, Vector3(0, -0.20, 0), 0.062, 0.044, 0.40, sock_mat)
	_add_capsule(right_calf, Vector3(0, -0.42, 0.05), 0.044, 0.21, boot_mat, Vector3(1.0, 0.72, 1.0), Vector3(90, 0, 0))

func apply_team_kit(team: Dictionary) -> void:
	if shirt_mat: shirt_mat.albedo_color = team.get("shirt", Color("#38bdf8"))
	if stripe_mat: stripe_mat.albedo_color = team.get("stripe", Color("#ffffff"))
	if shorts_mat: shorts_mat.albedo_color = team.get("shorts", Color("#f8fafc"))
	if sock_mat: sock_mat.albedo_color = team.get("socks", Color("#f8fafc"))
	if num_back_lbl:
		num_back_lbl.text = "%s\n%s" % [str(team.get("kicker_name", "10")), str(team.get("kicker_num", "10"))]

func reset_ready() -> void:
	anim_state = "ReadyStance"
	state_time = 0.0
	kick_impact_triggered = false
	kicker_pos = START_POS
	root.position = START_POS
	root.rotation_degrees = Vector3(0.0, 172.0, 0.0) # Ligero perfil diagonal hacia el balón

func start_runup() -> void:
	anim_state = "RunUp"
	state_time = 0.0
	kick_impact_triggered = false
	kicker_pos = START_POS

func trigger_reaction(was_goal: bool) -> void:
	last_shot_was_goal = was_goal
	anim_state = "Reaction"
	state_time = 0.0

func update_kicker(dt: float) -> bool:
	# Devuelve true en el instante exacto del impacto del botín con el balón
	state_time += dt
	var impact_now: bool = false

	if anim_state == "ReadyStance":
		var breath: float = sin(state_time * 3.2) * 0.016
		root.position = START_POS
		root.rotation_degrees = Vector3(0.0, 172.0, 0.0)
		pelvis.position = Vector3(0, 0.89 + breath, 0)
		torso.rotation = Vector3(0.08, 0.0, 0.0)
		left_shoulder.rotation = Vector3(-0.18, 0.0, 0.22)
		left_forearm.rotation = Vector3(-0.55, 0.0, 0.0)
		right_shoulder.rotation = Vector3(-0.18, 0.0, -0.22)
		right_forearm.rotation = Vector3(-0.55, 0.0, 0.0)
		left_hip.rotation = Vector3(-0.12, 0.0, 0.04)
		left_calf.rotation = Vector3(0.18, 0.0, 0.0)
		right_hip.rotation = Vector3(0.08, 0.0, -0.04)
		right_calf.rotation = Vector3(0.14, 0.0, 0.0)

	elif anim_state == "RunUp":
		var p: float = clampf(state_time / RUNUP_DURATION, 0.0, 1.0)
		kicker_pos = START_POS.lerp(STRIKE_POS, p)
		root.position = kicker_pos
		root.rotation_degrees = Vector3(0.0, lerpf(172.0, 180.0, p), 0.0)

		var stride: float = sin(p * PI * 3.2)
		var bounce: float = absf(stride) * 0.055
		pelvis.position = Vector3(0, 0.88 + bounce, 0)
		torso.rotation = Vector3(0.22, -stride * 0.14, 0.0)

		# Braceo y zancada natural (rodillas SIEMPRE >= 0, codos SIEMPRE <= 0)
		left_hip.rotation = Vector3(-0.35 + stride * 0.55, 0.0, 0.04)
		left_calf.rotation = Vector3(clampf(0.45 + maxf(0.0, -stride) * 0.85, 0.1, 1.9), 0.0, 0.0)
		right_hip.rotation = Vector3(-0.35 - stride * 0.55, 0.0, -0.04)
		right_calf.rotation = Vector3(clampf(0.45 + maxf(0.0, stride) * 0.85, 0.1, 1.9), 0.0, 0.0)

		left_shoulder.rotation = Vector3(-0.25 - stride * 0.55, 0.0, 0.25)
		left_forearm.rotation = Vector3(-1.05, 0.0, 0.0)
		right_shoulder.rotation = Vector3(-0.25 + stride * 0.55, 0.0, -0.25)
		right_forearm.rotation = Vector3(-1.05, 0.0, 0.0)

		if p >= 1.0 and not kick_impact_triggered:
			kick_impact_triggered = true
			impact_now = true
			anim_state = "KickStrike"
			state_time = 0.0

	elif anim_state == "KickStrike":
		# Acompañamiento del latigazo de golpeo con pierna derecha (follow-through)
		var p: float = clampf(state_time / 0.34, 0.0, 1.0)
		var swing: float = sin(p * PI * 0.65)
		root.position = STRIKE_POS + Vector3(0, 0, -p * 0.35)
		pelvis.position = Vector3(0, 0.86, 0)
		torso.rotation = Vector3(-0.08 * swing, -0.28 * swing, 0.14 * swing)

		# Pierna izquierda plantada de apoyo; pierna derecha sube hacia adelante (-X rotation)
		left_hip.rotation = Vector3(-0.18, 0.0, 0.06)
		left_calf.rotation = Vector3(0.28, 0.0, 0.0)
		right_hip.rotation = Vector3(-1.18 * swing, 0.0, -0.08)
		right_calf.rotation = Vector3(lerpf(0.95, 0.18, swing), 0.0, 0.0)

		# Brazo izquierdo abre para equilibrio
		left_shoulder.rotation = Vector3(-0.45, 0.0, 0.92 * swing)
		left_forearm.rotation = Vector3(-0.45, 0.0, 0.0)
		right_shoulder.rotation = Vector3(0.32 * swing, 0.0, -0.35)
		right_forearm.rotation = Vector3(-0.65, 0.0, 0.0)

	elif anim_state == "Reaction":
		var p: float = clampf(state_time / 0.55, 0.0, 1.0)
		pelvis.position = Vector3(0, 0.90 + (absf(sin(state_time * 8.0)) * 0.08 if last_shot_was_goal else 0.0), 0)
		left_hip.rotation = Vector3(-0.10, 0.0, 0.05)
		left_calf.rotation = Vector3(0.14, 0.0, 0.0)
		right_hip.rotation = Vector3(-0.10, 0.0, -0.05)
		right_calf.rotation = Vector3(0.14, 0.0, 0.0)
		if last_shot_was_goal:
			# Festejo levantando ambos brazos al cielo
			torso.rotation = Vector3(-0.12 * p, 0.0, 0.0)
			left_shoulder.rotation = Vector3(-2.35 * p, 0.0, 0.52 * p)
			left_forearm.rotation = Vector3(-0.25, 0.0, 0.0)
			right_shoulder.rotation = Vector3(-2.35 * p, 0.0, -0.52 * p)
			right_forearm.rotation = Vector3(-0.25, 0.0, 0.0)
		else:
			# Lamento llevando manos a la cabeza
			torso.rotation = Vector3(0.18 * p, 0.0, 0.0)
			left_shoulder.rotation = Vector3(-1.65 * p, 0.0, 0.45 * p)
			left_forearm.rotation = Vector3(-1.85 * p, 0.0, 0.0)
			right_shoulder.rotation = Vector3(-1.65 * p, 0.0, -0.45 * p)
			right_forearm.rotation = Vector3(-1.85 * p, 0.0, 0.0)

	return impact_now

func _add_sphere(parent: Node3D, pos: Vector3, radius: float, mat: Material, sc: Vector3 = Vector3.ONE) -> void:
	var m: MeshInstance3D = MeshInstance3D.new()
	var s: SphereMesh = SphereMesh.new()
	s.radius = radius; s.height = radius * 2.0
	m.mesh = s; m.material_override = mat; m.position = pos; m.scale = sc
	parent.add_child(m)

func _add_cylinder(parent: Node3D, pos: Vector3, top_r: float, bot_r: float, h: float, mat: Material) -> void:
	var m: MeshInstance3D = MeshInstance3D.new()
	var c: CylinderMesh = CylinderMesh.new()
	c.top_radius = top_r; c.bottom_radius = bot_r; c.height = h
	m.mesh = c; m.material_override = mat; m.position = pos
	parent.add_child(m)

func _add_capsule(parent: Node3D, pos: Vector3, r: float, h: float, mat: Material, sc: Vector3 = Vector3.ONE, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var m: MeshInstance3D = MeshInstance3D.new()
	var c: CapsuleMesh = CapsuleMesh.new()
	c.radius = r; c.height = h
	m.mesh = c; m.material_override = mat; m.position = pos; m.scale = sc; m.rotation_degrees = rot_deg
	parent.add_child(m)

func _add_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material) -> void:
	var m: MeshInstance3D = MeshInstance3D.new()
	var b: BoxMesh = BoxMesh.new()
	b.size = sz
	m.mesh = b; m.material_override = mat; m.position = pos
	parent.add_child(m)
