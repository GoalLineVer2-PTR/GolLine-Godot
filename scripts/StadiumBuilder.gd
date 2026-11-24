extends Node3D
class_name StadiumBuilder

const GOAL_WIDTH: float = 7.32
const GOAL_HALF_WIDTH: float = 3.66
const GOAL_HEIGHT: float = 2.44
const GOAL_DEPTH: float = 1.90
const POST_RADIUS: float = 0.06
const BALL_RADIUS: float = 0.11
const GOAL_LINE_Z: float = 0.0
const PENALTY_SPOT_Z: float = 11.0

var laser_plane_mesh: MeshInstance3D
var laser_plane_mat: StandardMaterial3D
var hawk_eye_ring: MeshInstance3D
var hawk_eye_mat: StandardMaterial3D
var aim_reticle: Node3D
var aim_reticle_mat: StandardMaterial3D
var jumbotron_title_lbl: Label3D
var jumbotron_sub_lbl: Label3D
var jumbotron_screen_mat: StandardMaterial3D
var crowd_nodes: Array[Node3D] = []
var crowd_base_y: Array[float] = []
var celebration_timer: float = 0.0

# Flecha 3D Dinámica de Fuerza y Efecto Carambola (nace en la pelota y crece/decrece con el clic mantenido)
var charge_arrow_group: Node3D
var arrow_segments: Array[MeshInstance3D] = []
var arrow_head: MeshInstance3D
var arrow_mat: StandardMaterial3D
var arrow_info_lbl: Label3D
const ARROW_SEG_COUNT: int = 16

# Estela 3D del balón en vuelo / replay
var trail_group: Node3D
var trail_dots: Array[MeshInstance3D] = []
const MAX_TRAIL_DOTS: int = 36

static func load_external_texture(res_path: String) -> Texture2D:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.load_from_file(abs_path)
		if img and not img.is_empty():
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null

func build_complete_stadium() -> void:
	name = "LaBomboneraStadium"
	_build_pitch_and_lines()
	_build_fifa_goal_and_glt_laser()
	_build_la_bombonera_stands_and_palcos()
	_build_jumbotron_and_floodlights()
	_build_dynamic_3d_charge_arrow()
	_build_3d_ball_trail()

func _make_mat(color: Color, rough: float = 0.6, metal: float = 0.0, emission: Color = Color(0, 0, 0), emission_energy: float = 0.0, alpha: float = 1.0, tex: Texture2D = null) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	if tex != null:
		m.albedo_texture = tex
	m.roughness = rough
	m.metallic = metal
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_energy
	return m

func _build_pitch_and_lines() -> void:
	var pitch_group: Node3D = Node3D.new()
	pitch_group.name = "PitchAndLines"
	add_child(pitch_group)

	var grass_tex: Texture2D = load_external_texture("res://assets/textures/Grass_Da_baseColor.jpg")
	var dark_grass: StandardMaterial3D = _make_mat(Color("#15803d"), 0.86, 0.0, Color.BLACK, 0.0, 1.0, grass_tex)
	var light_grass: StandardMaterial3D = _make_mat(Color("#22c55e"), 0.84, 0.0, Color.BLACK, 0.0, 1.0, grass_tex)
	if grass_tex != null:
		dark_grass.uv1_scale = Vector3(14.0, 2.0, 1.0)
		light_grass.uv1_scale = Vector3(14.0, 2.0, 1.0)

	var stripe_depth: float = 3.2
	for i in range(-6, 11):
		var stripe: MeshInstance3D = MeshInstance3D.new()
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(60.0, 0.08, stripe_depth)
		stripe.mesh = box
		stripe.material_override = light_grass if (i % 2 == 0) else dark_grass
		stripe.position = Vector3(0.0, -0.04, float(i) * stripe_depth)
		pitch_group.add_child(stripe)

	var line_mat: StandardMaterial3D = _make_mat(Color("#f8fafc"), 0.35, 0.0, Color("#f8fafc"), 0.18)
	_add_ground_line(pitch_group, Vector3(0, 0.003, 0.06), Vector2(46.0, 0.12), line_mat)
	_add_ground_line(pitch_group, Vector3(0, 0.003, 5.5), Vector2(18.32, 0.10), line_mat)
	_add_ground_line(pitch_group, Vector3(-9.16, 0.003, 2.75), Vector2(0.10, 5.5), line_mat)
	_add_ground_line(pitch_group, Vector3(9.16, 0.003, 2.75), Vector2(0.10, 5.5), line_mat)
	_add_ground_line(pitch_group, Vector3(0, 0.003, 16.5), Vector2(40.32, 0.10), line_mat)
	_add_ground_line(pitch_group, Vector3(-20.16, 0.003, 8.25), Vector2(0.10, 16.5), line_mat)
	_add_ground_line(pitch_group, Vector3(20.16, 0.003, 8.25), Vector2(0.10, 16.5), line_mat)

	var spot: MeshInstance3D = MeshInstance3D.new()
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.14
	cyl.bottom_radius = 0.14
	cyl.height = 0.008
	spot.mesh = cyl
	spot.material_override = line_mat
	spot.position = Vector3(0.0, 0.004, PENALTY_SPOT_Z)
	pitch_group.add_child(spot)

func _add_ground_line(parent: Node3D, pos: Vector3, size_xz: Vector2, mat: Material) -> void:
	var m: MeshInstance3D = MeshInstance3D.new()
	var b: BoxMesh = BoxMesh.new()
	b.size = Vector3(size_xz.x, 0.005, size_xz.y)
	m.mesh = b
	m.material_override = mat
	m.position = pos
	parent.add_child(m)

func _build_fifa_goal_and_glt_laser() -> void:
	var goal_group: Node3D = Node3D.new()
	goal_group.name = "FifaGoal"
	add_child(goal_group)

	var post_mat: StandardMaterial3D = _make_mat(Color("#ffffff"), 0.18, 0.22)
	var net_frame_mat: StandardMaterial3D = _make_mat(Color("#94a3b8"), 0.4, 0.5)
	var post_z: float = GOAL_LINE_Z + POST_RADIUS

	var signs: Array[float] = [-1.0, 1.0]
	for sx in signs:
		var post: MeshInstance3D = MeshInstance3D.new()
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = POST_RADIUS
		cyl.bottom_radius = POST_RADIUS
		cyl.height = GOAL_HEIGHT
		post.mesh = cyl
		post.material_override = post_mat
		post.position = Vector3(sx * GOAL_HALF_WIDTH, GOAL_HEIGHT * 0.5, post_z)
		goal_group.add_child(post)

		var back_post: MeshInstance3D = MeshInstance3D.new()
		var bcyl: CylinderMesh = CylinderMesh.new()
		bcyl.top_radius = 0.03
		bcyl.bottom_radius = 0.03
		bcyl.height = GOAL_HEIGHT
		back_post.mesh = bcyl
		back_post.material_override = net_frame_mat
		back_post.position = Vector3(sx * GOAL_HALF_WIDTH, GOAL_HEIGHT * 0.5, GOAL_LINE_Z - GOAL_DEPTH)
		goal_group.add_child(back_post)

	var crossbar: MeshInstance3D = MeshInstance3D.new()
	var ccyl: CylinderMesh = CylinderMesh.new()
	ccyl.top_radius = POST_RADIUS
	ccyl.bottom_radius = POST_RADIUS
	ccyl.height = GOAL_WIDTH + POST_RADIUS * 2.0
	crossbar.mesh = ccyl
	crossbar.material_override = post_mat
	crossbar.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	crossbar.position = Vector3(0.0, GOAL_HEIGHT, post_z)
	goal_group.add_child(crossbar)

	var net_mat: StandardMaterial3D = _make_mat(Color("#e2e8f0"), 0.7, 0.0, Color.BLACK, 0.0, 0.24)
	var back_net: MeshInstance3D = MeshInstance3D.new()
	var bn_box: BoxMesh = BoxMesh.new()
	bn_box.size = Vector3(GOAL_WIDTH, GOAL_HEIGHT, 0.02)
	back_net.mesh = bn_box
	back_net.material_override = net_mat
	back_net.position = Vector3(0.0, GOAL_HEIGHT * 0.5, GOAL_LINE_Z - GOAL_DEPTH)
	goal_group.add_child(back_net)

	var top_net: MeshInstance3D = MeshInstance3D.new()
	var tn_box: BoxMesh = BoxMesh.new()
	tn_box.size = Vector3(GOAL_WIDTH, 0.02, GOAL_DEPTH)
	top_net.mesh = tn_box
	top_net.material_override = net_mat
	top_net.position = Vector3(0.0, GOAL_HEIGHT, GOAL_LINE_Z - GOAL_DEPTH * 0.5)
	goal_group.add_child(top_net)

	for sx in signs:
		var side_net: MeshInstance3D = MeshInstance3D.new()
		var sn_box: BoxMesh = BoxMesh.new()
		sn_box.size = Vector3(0.02, GOAL_HEIGHT, GOAL_DEPTH)
		side_net.mesh = sn_box
		side_net.material_override = net_mat
		side_net.position = Vector3(sx * GOAL_HALF_WIDTH, GOAL_HEIGHT * 0.5, GOAL_LINE_Z - GOAL_DEPTH * 0.5)
		goal_group.add_child(side_net)

	laser_plane_mat = _make_mat(Color("#38bdf8"), 0.2, 0.0, Color("#38bdf8"), 0.8, 0.16)
	laser_plane_mesh = MeshInstance3D.new()
	var lp_box: BoxMesh = BoxMesh.new()
	lp_box.size = Vector3(GOAL_WIDTH, GOAL_HEIGHT, 0.01)
	laser_plane_mesh.mesh = lp_box
	laser_plane_mesh.material_override = laser_plane_mat
	laser_plane_mesh.position = Vector3(0.0, GOAL_HEIGHT * 0.5, GOAL_LINE_Z)
	goal_group.add_child(laser_plane_mesh)

	hawk_eye_mat = _make_mat(Color("#38bdf8"), 0.2, 0.0, Color("#38bdf8"), 1.2, 0.75)
	hawk_eye_ring = MeshInstance3D.new()
	var h_cyl: CylinderMesh = CylinderMesh.new()
	h_cyl.top_radius = BALL_RADIUS
	h_cyl.bottom_radius = BALL_RADIUS
	h_cyl.height = 0.008
	hawk_eye_ring.mesh = h_cyl
	hawk_eye_ring.material_override = hawk_eye_mat
	hawk_eye_ring.position = Vector3(0.0, 0.006, PENALTY_SPOT_Z)
	add_child(hawk_eye_ring)

	aim_reticle = Node3D.new()
	aim_reticle_mat = _make_mat(Color("#38bdf8"), 0.2, 0.0, Color("#38bdf8"), 1.8, 0.90)
	var ret_ring: MeshInstance3D = MeshInstance3D.new()
	var r_torus: TorusMesh = TorusMesh.new()
	r_torus.inner_radius = 0.16
	r_torus.outer_radius = 0.21
	ret_ring.mesh = r_torus
	ret_ring.material_override = aim_reticle_mat
	ret_ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	aim_reticle.add_child(ret_ring)
	aim_reticle.position = Vector3(0.0, 1.1, GOAL_LINE_Z + 0.03)
	add_child(aim_reticle)

func _build_dynamic_3d_charge_arrow() -> void:
	charge_arrow_group = Node3D.new()
	charge_arrow_group.name = "DynamicChargeArrow3D"
	charge_arrow_group.visible = false
	add_child(charge_arrow_group)

	arrow_mat = _make_mat(Color("#38bdf8"), 0.15, 0.1, Color("#38bdf8"), 2.2, 0.92)

	for i in range(ARROW_SEG_COUNT):
		var seg: MeshInstance3D = MeshInstance3D.new()
		var sph: SphereMesh = SphereMesh.new()
		var r: float = lerpf(0.055, 0.095, float(i) / float(ARROW_SEG_COUNT))
		sph.radius = r
		sph.height = r * 2.0
		seg.mesh = sph
		seg.material_override = arrow_mat
		charge_arrow_group.add_child(seg)
		arrow_segments.append(seg)

	# Punta cónica 3D de la flecha
	arrow_head = MeshInstance3D.new()
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = 0.001
	cone.bottom_radius = 0.22
	cone.height = 0.52
	arrow_head.mesh = cone
	arrow_head.material_override = arrow_mat
	charge_arrow_group.add_child(arrow_head)

	# Etiqueta 3D flotante sobre la flecha (muestra Fuerza % y Efecto Carambola en vivo)
	arrow_info_lbl = Label3D.new()
	arrow_info_lbl.font_size = 44
	arrow_info_lbl.outline_size = 10
	arrow_info_lbl.modulate = Color("#facc15")
	arrow_info_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	charge_arrow_group.add_child(arrow_info_lbl)

func update_charge_arrow_3d(is_vis: bool, start_pos: Vector3, target_x_w: float, target_y_w: float, power_n: float, curve_n: float) -> void:
	if not charge_arrow_group:
		return
	charge_arrow_group.visible = is_vis
	if not is_vis:
		return

	# Color dinámico según la potencia (Celeste -> Verde -> Amarillo -> Rojo Fuego)
	var col: Color = Color("#38bdf8")
	if power_n > 0.82:
		col = Color("#ef4444")
	elif power_n > 0.58:
		col = Color("#facc15")
	elif power_n > 0.35:
		col = Color("#10b981")

	arrow_mat.albedo_color = col
	arrow_mat.emission = col

	# La longitud de la flecha crece y decrece entre 18% y 98% de la distancia al arco según power_n
	var reach_frac: float = clampf((power_n - 0.15) / 0.85, 0.15, 0.98)
	var end_pos: Vector3 = Vector3(target_x_w, target_y_w, GOAL_LINE_Z)

	# Curvatura lateral y vertical (efecto carambola / comba al subir o bajar el mouse)
	var lateral_arc: float = -curve_n * 2.15
	var vertical_lift: float = (0.55 + power_n * 0.85) + curve_n * 0.45

	var prev_pt: Vector3 = start_pos
	var tip_pt: Vector3 = start_pos

	for i in range(ARROW_SEG_COUNT):
		var s_frac: float = (float(i + 1) / float(ARROW_SEG_COUNT)) * reach_frac
		var pt: Vector3 = start_pos.lerp(end_pos, s_frac)
		var parabola: float = sin(s_frac * PI)
		pt.x += lateral_arc * parabola
		pt.y = maxf(BALL_RADIUS, pt.y + vertical_lift * parabola)
		arrow_segments[i].position = pt
		var sc: float = 0.75 + power_n * 0.65
		arrow_segments[i].scale = Vector3(sc, sc, sc)
		if i == ARROW_SEG_COUNT - 2:
			prev_pt = pt
		if i == ARROW_SEG_COUNT - 1:
			tip_pt = pt

	arrow_head.position = tip_pt
	var dir_vec: Vector3 = (tip_pt - prev_pt).normalized()
	if dir_vec.length_squared() > 0.001:
		var up_axis: Vector3 = Vector3.UP if absf(dir_vec.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		var basis_look: Basis = Basis.looking_at(dir_vec, up_axis)
		# Rotar +90 grados en X porque CylinderMesh apunta en +Y local y looking_at apunta en -Z
		arrow_head.basis = basis_look * Basis(Vector3.RIGHT, -PI * 0.5)
	var head_sc: float = 0.85 + power_n * 0.55
	arrow_head.scale = Vector3(head_sc, head_sc, head_sc)

	var is_outside: bool = absf(target_x_w) > GOAL_HALF_WIDTH or target_y_w > GOAL_HEIGHT
	var zone_txt: String = "⚠️ FUERA DEL ARCO" if is_outside else "✅ DENTRO DEL ARCO"
	var curve_txt: String = "Recto" if absf(curve_n) < 0.08 else ("Carambola %+.2f" % curve_n)
	arrow_info_lbl.position = tip_pt + Vector3(0.0, 0.42, 0.0)
	arrow_info_lbl.text = "FUERZA: %d%% | %s\n%s" % [int(round(power_n * 100.0)), curve_txt, zone_txt]
	arrow_info_lbl.modulate = Color("#f87171") if is_outside else col

func _build_3d_ball_trail() -> void:
	trail_group = Node3D.new()
	trail_group.name = "BallTrail3D"
	add_child(trail_group)
	var t_mat: StandardMaterial3D = _make_mat(Color("#38bdf8"), 0.2, 0.0, Color("#38bdf8"), 1.5, 0.65)
	var t_sph: SphereMesh = SphereMesh.new()
	t_sph.radius = 0.038
	t_sph.height = 0.076
	for i in range(MAX_TRAIL_DOTS):
		var d: MeshInstance3D = MeshInstance3D.new()
		d.mesh = t_sph
		d.material_override = t_mat
		d.visible = false
		trail_group.add_child(d)
		trail_dots.append(d)

func update_ball_trail_3d(frames: Array, max_index: int) -> void:
	var total: int = mini(max_index, frames.size())
	var step: int = maxi(1, int(ceil(float(total) / float(MAX_TRAIL_DOTS))))
	for i in range(MAX_TRAIL_DOTS):
		var f_idx: int = i * step
		if f_idx < total:
			var f: Dictionary = frames[f_idx]
			trail_dots[i].position = Vector3(float(f.get("bx", 0)), float(f.get("by", 0.11)), float(f.get("bz", 0)))
			trail_dots[i].visible = true
		else:
			trail_dots[i].visible = false

func _build_la_bombonera_stands_and_palcos() -> void:
	var stands: Node3D = Node3D.new()
	stands.name = "LaBomboneraGrandstands"
	add_child(stands)

	var crowd_tex: Texture2D = load_external_texture("res://assets/textures/popu_29_baseColor.jpg")
	var navy_mat: StandardMaterial3D = _make_mat(Color("#0b1d3a"), 0.85)
	var blue_tier_mat: StandardMaterial3D = _make_mat(Color("#153874"), 0.78, 0.0, Color.BLACK, 0.0, 1.0, crowd_tex)
	var gold_band_mat: StandardMaterial3D = _make_mat(Color("#facc15"), 0.38, 0.15, Color("#facc15"), 0.25)
	var led_mat: StandardMaterial3D = _make_mat(Color("#0284c7"), 0.3, 0.1, Color("#38bdf8"), 1.1)

	var back_led: MeshInstance3D = MeshInstance3D.new()
	var bled_box: BoxMesh = BoxMesh.new()
	bled_box.size = Vector3(44.0, 1.05, 0.25)
	back_led.mesh = bled_box
	back_led.material_override = led_mat
	back_led.position = Vector3(0.0, 0.55, -5.8)
	stands.add_child(back_led)

	var tier_y: Array[float] = [2.6, 7.6, 13.0]
	var tier_z: Array[float] = [-12.5, -17.0, -21.5]
	var tier_w: Array[float] = [46.0, 50.0, 54.0]
	var tier_h: Array[float] = [4.2, 4.6, 5.0]
	var tier_d: Array[float] = [7.0, 6.5, 6.0]

	for idx in range(3):
		var tier: MeshInstance3D = MeshInstance3D.new()
		var tbox: BoxMesh = BoxMesh.new()
		tbox.size = Vector3(tier_w[idx], tier_h[idx], tier_d[idx])
		tier.mesh = tbox
		tier.material_override = blue_tier_mat if idx != 1 else navy_mat
		tier.position = Vector3(0.0, tier_y[idx], tier_z[idx])
		stands.add_child(tier)

		var fascia: MeshInstance3D = MeshInstance3D.new()
		var fbox: BoxMesh = BoxMesh.new()
		fbox.size = Vector3(tier_w[idx], 0.75, 0.35)
		fascia.mesh = fbox
		fascia.material_override = gold_band_mat
		fascia.position = Vector3(0.0, tier_y[idx] + tier_h[idx] * 0.45, tier_z[idx] + tier_d[idx] * 0.51)
		stands.add_child(fascia)

	var ribbon_gold: StandardMaterial3D = _make_mat(Color("#facc15"), 0.5, 0.0, Color("#facc15"), 0.2)
	var ribbon_blue: StandardMaterial3D = _make_mat(Color("#1d4ed8"), 0.5, 0.0, Color("#1d4ed8"), 0.2)
	var rib_xs: Array[float] = [-14.0, -7.0, 0.0, 7.0, 14.0]
	for i in range(rib_xs.size()):
		var rx: float = rib_xs[i]
		var rib: MeshInstance3D = MeshInstance3D.new()
		var rbox: BoxMesh = BoxMesh.new()
		rbox.size = Vector3(1.6, 14.5, 0.3)
		rib.mesh = rbox
		rib.material_override = ribbon_gold if (i % 2 == 0) else ribbon_blue
		rib.rotation_degrees = Vector3(24.0, 0.0, 0.0)
		rib.position = Vector3(rx, 7.5, -14.0)
		stands.add_child(rib)

	var palcos_tower: MeshInstance3D = MeshInstance3D.new()
	var pbox: BoxMesh = BoxMesh.new()
	pbox.size = Vector3(4.5, 16.5, 36.0)
	palcos_tower.mesh = pbox
	palcos_tower.material_override = navy_mat
	palcos_tower.position = Vector3(25.2, 8.25, 2.0)
	stands.add_child(palcos_tower)

	var glass_mat: StandardMaterial3D = _make_mat(Color("#fef08a"), 0.2, 0.3, Color("#fde047"), 0.75)
	for floor_i in range(4):
		var balcony: MeshInstance3D = MeshInstance3D.new()
		var bbox: BoxMesh = BoxMesh.new()
		bbox.size = Vector3(0.25, 1.4, 33.5)
		balcony.mesh = bbox
		balcony.material_override = glass_mat if floor_i != 1 else gold_band_mat
		balcony.position = Vector3(22.9, 3.2 + float(floor_i) * 3.4, 2.0)
		stands.add_child(balcony)

	var fan_colors: Array[StandardMaterial3D] = [
		_make_mat(Color("#facc15"), 0.5, 0.0, Color("#facc15"), 0.3),
		_make_mat(Color("#1d4ed8"), 0.5, 0.0, Color("#1d4ed8"), 0.2),
		_make_mat(Color("#38bdf8"), 0.5, 0.0)
	]
	var fan_mesh: SphereMesh = SphereMesh.new()
	fan_mesh.radius = 0.22
	fan_mesh.height = 0.55

	for i in range(110):
		var fan: MeshInstance3D = MeshInstance3D.new()
		fan.mesh = fan_mesh
		fan.material_override = fan_colors[i % fan_colors.size()]
		var fx: float = randf_range(-21.0, 21.0)
		var tier_idx: int = i % 3
		var fy: float = 4.9 + float(tier_idx) * 5.0 + randf_range(0.0, 0.8)
		var fz: float = -11.2 - float(tier_idx) * 4.5 + randf_range(-1.2, 1.2)
		fan.position = Vector3(fx, fy, fz)
		stands.add_child(fan)
		crowd_nodes.append(fan)
		crowd_base_y.append(fy)

func _build_jumbotron_and_floodlights() -> void:
	var jumbo_group: Node3D = Node3D.new()
	jumbo_group.name = "StadiumJumbotron"
	jumbo_group.position = Vector3(0.0, 18.2, -22.0)
	add_child(jumbo_group)

	jumbotron_screen_mat = _make_mat(Color("#09152b"), 0.25, 0.1, Color("#0f2942"), 0.8)
	var screen: MeshInstance3D = MeshInstance3D.new()
	var sbox: BoxMesh = BoxMesh.new()
	sbox.size = Vector3(13.5, 4.4, 0.5)
	screen.mesh = sbox
	screen.material_override = jumbotron_screen_mat
	jumbo_group.add_child(screen)

	jumbotron_title_lbl = Label3D.new()
	jumbotron_title_lbl.text = "VAR EN VIVO • GLT 240Hz"
	jumbotron_title_lbl.font_size = 96
	jumbotron_title_lbl.modulate = Color("#38bdf8")
	jumbotron_title_lbl.outline_size = 14
	jumbotron_title_lbl.position = Vector3(0.0, 0.65, 0.30)
	jumbo_group.add_child(jumbotron_title_lbl)

	jumbotron_sub_lbl = Label3D.new()
	jumbotron_sub_lbl.text = "LA BOMBONERA • SENSOR ACTIVO"
	jumbotron_sub_lbl.font_size = 56
	jumbotron_sub_lbl.modulate = Color("#facc15")
	jumbotron_sub_lbl.outline_size = 10
	jumbotron_sub_lbl.position = Vector3(0.0, -0.85, 0.30)
	jumbo_group.add_child(jumbotron_sub_lbl)

	var light_xs: Array[float] = [-18.0, 18.0]
	for sx in light_xs:
		var omni: OmniLight3D = OmniLight3D.new()
		omni.position = Vector3(sx, 21.0, -8.0)
		omni.light_color = Color("#f8fafc")
		omni.light_energy = 2.2
		omni.omni_range = 48.0
		add_child(omni)

func update_jumbotron(status: String, detail_text: String) -> void:
	if not jumbotron_title_lbl or not jumbotron_sub_lbl:
		return
	if status == "gol":
		jumbotron_title_lbl.text = "⚽ ¡GOL VÁLIDO! ⚽"
		jumbotron_title_lbl.modulate = Color("#4ade80")
		jumbotron_sub_lbl.text = detail_text
		celebration_timer = 4.2
	elif status == "nogol":
		jumbotron_title_lbl.text = "❌ NO ES GOL ❌"
		jumbotron_title_lbl.modulate = Color("#f87171")
		jumbotron_sub_lbl.text = detail_text
	else:
		jumbotron_title_lbl.text = "VAR EN VIVO • GLT 240Hz"
		jumbotron_title_lbl.modulate = Color("#38bdf8")
		jumbotron_sub_lbl.text = detail_text

func update_stadium_dynamics(dt: float, time_sec: float, ball_pos: Vector3, current_pct: float, show_laser: bool, show_hawkeye: bool) -> void:
	if celebration_timer > 0.0:
		celebration_timer = maxf(0.0, celebration_timer - dt)

	var is_celeb: bool = celebration_timer > 0.0
	var amp: float = 0.32 if is_celeb else 0.09
	var freq: float = 13.0 if is_celeb else 5.5
	for i in range(crowd_nodes.size()):
		var n: Node3D = crowd_nodes[i]
		n.position.y = crowd_base_y[i] + absf(sin(time_sec * freq + float(i) * 0.43)) * amp

	if laser_plane_mesh:
		laser_plane_mesh.visible = show_laser
		if current_pct >= 100.0:
			laser_plane_mat.albedo_color = Color(0.06, 0.72, 0.50, 0.28)
			laser_plane_mat.emission = Color("#10b981")
		elif current_pct > 0.0:
			laser_plane_mat.albedo_color = Color(0.94, 0.27, 0.27, 0.26)
			laser_plane_mat.emission = Color("#ef4444")
		else:
			laser_plane_mat.albedo_color = Color(0.22, 0.74, 0.97, 0.14)
			laser_plane_mat.emission = Color("#38bdf8")

	if hawk_eye_ring:
		hawk_eye_ring.visible = show_hawkeye
		hawk_eye_ring.position = Vector3(ball_pos.x, 0.006, ball_pos.z)
		if (ball_pos.z + BALL_RADIUS) <= GOAL_LINE_Z and absf(ball_pos.x) <= GOAL_HALF_WIDTH:
			hawk_eye_mat.albedo_color = Color("#10b981")
			hawk_eye_mat.emission = Color("#10b981")
		elif current_pct > 0.0:
			hawk_eye_mat.albedo_color = Color("#f59e0b")
			hawk_eye_mat.emission = Color("#f59e0b")
		else:
			hawk_eye_mat.albedo_color = Color("#38bdf8")
			hawk_eye_mat.emission = Color("#38bdf8")
