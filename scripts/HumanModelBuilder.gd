extends RefCounted
class_name HumanModelBuilder

# Carga Character.fbx en runtime con FBXDocument (Godot 4.3 ufbx), convierte
# ImporterMeshInstance3D -> MeshInstance3D con Skin real, manos reales para el pateador,
# parecido por jugador (piel, pelo, barba, altura) y orientación de huesos en espacio del personaje.

static func _load_tex(res_path: String) -> Texture2D:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.load_from_file(abs_path)
		if img and not img.is_empty():
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null

static func _make_pbr(col: Color, rough: float, metal: float, tex_path: String = "") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if tex_path != "":
		var t: Texture2D = _load_tex(tex_path)
		if t != null:
			m.albedo_texture = t
	m.roughness = rough
	m.metallic = metal
	return m

static func _make_skin_shader_mat(tex_path: String, initial_skin: Color, ref_skin: Color) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform sampler2D albedo_tex : source_color;
uniform vec3 target_skin : source_color = vec3(0.92, 0.74, 0.60);
uniform vec3 ref_skin : source_color = vec3(0.45, 0.27, 0.20);
void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	vec3 ratio = clamp(tex / max(ref_skin, vec3(0.05)), vec3(0.0), vec3(1.65));
	ALBEDO = clamp(ratio * target_skin, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.48;
	METALLIC = 0.02;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	var t: Texture2D = _load_tex(tex_path)
	if t != null:
		sm.set_shader_parameter("albedo_tex", t)
	sm.set_shader_parameter("target_skin", initial_skin)
	sm.set_shader_parameter("ref_skin", ref_skin)
	return sm

static func build_human_character(target_height_m: float, show_gloves: bool) -> Dictionary:
	var abs_path: String = ProjectSettings.globalize_path("res://assets/models/player/Character.fbx")
	var doc := FBXDocument.new()
	var state := FBXState.new()
	if doc.append_from_file(abs_path, state) != OK:
		return {}

	var raw_scene: Node = doc.generate_scene(state)
	if raw_scene == null:
		return {}

	var raw_sk: Skeleton3D = raw_scene.find_child("Skeleton3D", true, false)
	if raw_sk == null:
		raw_scene.queue_free()
		return {}

	# Materiales PBR dedicados (head y body usan ShaderMaterial normalizado para remapeo fiel de piel)
	var kit_mat: StandardMaterial3D = _make_pbr(Color("#ffffff"), 0.48, 0.04, "res://assets/textures/kit.png")
	var sock_mat: StandardMaterial3D = _make_pbr(Color("#ffffff"), 0.56, 0.02, "res://assets/textures/Socks.png")
	var body_mat: ShaderMaterial = _make_skin_shader_mat("res://assets/textures/limbs.png", Color("#f2cbb0"), Color(0.44, 0.27, 0.20))
	var hand_skin_mat: StandardMaterial3D = _make_pbr(Color("#f2cbb0"), 0.48, 0.02)
	var boot_mat: StandardMaterial3D = _make_pbr(Color("#ffffff"), 0.28, 0.25, "res://assets/textures/boots.png")
	var glove_mat: StandardMaterial3D = _make_pbr(Color("#ffffff"), 0.32, 0.08, "res://assets/textures/gloves.png")
	var head_mat: ShaderMaterial = _make_skin_shader_mat("res://assets/textures/head.jpg", Color("#f2cbb0"), Color(0.45, 0.26, 0.19))
	var eye_mat: StandardMaterial3D = _make_pbr(Color("#f8fafc"), 0.14, 0.05)

	var mat_map: Dictionary = {
		"kit": kit_mat,
		"socks": sock_mat,
		"body": body_mat,
		"hand_skin": hand_skin_mat,
		"boots": boot_mat,
		"gloaves": glove_mat,
		"head": head_mat,
		"eyes": eye_mat
	}

	var to_replace: Array[ImporterMeshInstance3D] = []
	for ch in raw_sk.get_children():
		if ch is ImporterMeshInstance3D:
			to_replace.append(ch)

	var min_z_local: float = 999.0
	var max_z_local: float = -999.0
	var meshes: Dictionary = {}

	for imi in to_replace:
		var arr_mesh: ArrayMesh = imi.mesh.get_mesh() if imi.mesh else null
		if arr_mesh != null:
			var aabb: AABB = arr_mesh.get_aabb()
			min_z_local = minf(min_z_local, aabb.position.z)
			max_z_local = maxf(max_z_local, aabb.position.z + aabb.size.z)

			var mi := MeshInstance3D.new()
			mi.name = imi.name
			mi.mesh = arr_mesh
			mi.skin = imi.skin
			mi.transform = imi.transform
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if imi.name == "gloaves":
				# Si es pateador (show_gloves=false), conservamos la malla con material de piel humana
				# para que tenga manos reales con dedos pegadas a las muñecas (nunca sin manos)
				mi.material_override = glove_mat if show_gloves else hand_skin_mat
				mi.visible = true
			elif mat_map.has(imi.name):
				mi.material_override = mat_map[imi.name]
			raw_sk.add_child(mi)
			mi.skeleton = NodePath("..")
			meshes[imi.name] = mi
		raw_sk.remove_child(imi)
		imi.queue_free()

	# Si es pateador, afinamos ligeramente la escala de los huesos hand.L/hand.R para que sean manos y no guantes acolchados
	if not show_gloves:
		for hbone in ["hand.L", "hand.R"]:
			var hi: int = raw_sk.find_bone(hbone)
			if hi >= 0:
				raw_sk.set_bone_pose_scale(hi, Vector3(0.78, 0.82, 0.72))

	var model_root := Node3D.new()
	model_root.name = "HumanModelRoot"
	model_root.add_child(raw_scene)

	var raw_h: float = maxf(0.001, max_z_local - min_z_local)
	var metarig: Node3D = raw_scene.find_child("metarig", true, false)
	var meta_scale: float = metarig.scale.y if metarig else 1.0
	var current_h: float = raw_h * absf(meta_scale)
	var scale_fix: float = target_height_m / maxf(0.01, current_h)

	raw_scene.scale = Vector3.ONE * scale_fix
	raw_scene.position = Vector3(0.0, -min_z_local * absf(meta_scale) * scale_fix, 0.0)

	# Crear BoneAttachment3D para colliders, POV y accesorios de parecido facial/cabello
	var attachments: Dictionary = {}
	var bone_names: Array[String] = [
		"spine", "spine.002", "spine.006",
		"upper_arm.L", "forearm.L", "hand.L",
		"upper_arm.R", "forearm.R", "hand.R",
		"thigh.L", "shin.L", "foot.L",
		"thigh.R", "shin.R", "foot.R"
	]
	for bname in bone_names:
		var bi: int = raw_sk.find_bone(bname)
		if bi >= 0:
			var ba := BoneAttachment3D.new()
			ba.name = "Attach_" + bname.replace(".", "_")
			ba.bone_name = bname
			raw_sk.add_child(ba)
			attachments[bname] = ba

	# Nodo contenedor de cabello y barba atado al hueso real de la cabeza (spine.006)
	var head_acc := Node3D.new()
	head_acc.name = "HeadLikeness"
	if attachments.has("spine.006"):
		attachments["spine.006"].add_child(head_acc)

	var bone_indices: Dictionary = {}
	var rest_rots: Dictionary = {}
	var rest_pos: Dictionary = {}
	for i in range(raw_sk.get_bone_count()):
		var bn: String = raw_sk.get_bone_name(i)
		bone_indices[bn] = i
		var r: Transform3D = raw_sk.get_bone_rest(i)
		rest_rots[bn] = r.basis.get_rotation_quaternion()
		rest_pos[bn] = r.origin

	return {
		"model_root": model_root,
		"raw_scene": raw_scene,
		"current_h": current_h,
		"min_z_local": min_z_local,
		"meta_scale": meta_scale,
		"skeleton": raw_sk,
		"bone_indices": bone_indices,
		"rest_rots": rest_rots,
		"rest_pos": rest_pos,
		"attachments": attachments,
		"head_acc": head_acc,
		"meshes": meshes,
		"materials": mat_map,
		"show_gloves": show_gloves
	}

static func apply_player_likeness(
	rig: Dictionary,
	skin_col: Color,
	hair_col: Color,
	hair_style: String,
	has_beard: bool,
	height_m: float
) -> void:
	if rig.is_empty():
		return

	# 1. Escala real según la estatura del jugador (ej. Messi 1.70m vs Courtois 1.99m)
	var raw_scene: Node3D = rig["raw_scene"]
	var current_h: float = float(rig["current_h"])
	var min_z_local: float = float(rig["min_z_local"])
	var meta_scale: float = float(rig["meta_scale"])
	var scale_fix: float = clampf(height_m, 1.62, 2.05) / maxf(0.01, current_h)
	raw_scene.scale = Vector3.ONE * scale_fix
	raw_scene.position = Vector3(0.0, -min_z_local * absf(meta_scale) * scale_fix, 0.0)

	# 2. Tono de piel consistente y exacto en rostro, brazos/piernas y manos
	var mats: Dictionary = rig["materials"]
	var head_mat = mats.get("head", null)
	var body_mat = mats.get("body", null)
	var hand_mat: StandardMaterial3D = mats.get("hand_skin", null)
	if head_mat is ShaderMaterial:
		head_mat.set_shader_parameter("target_skin", skin_col)
	if body_mat is ShaderMaterial:
		body_mat.set_shader_parameter("target_skin", skin_col)
	if hand_mat:
		hand_mat.albedo_color = skin_col

	# 3. Cabello estilizado y barba atados al hueso de la cabeza (en espacio local del hueso spine.006)
	var head_acc: Node3D = rig.get("head_acc", null)
	if head_acc == null:
		return
	for c in head_acc.get_children():
		head_acc.remove_child(c)
		c.queue_free()

	# En el espacio de spine.006, el hueso tiene escala interna ~0.01 (1 unidad = 100m en metarig)
	var u: float = 0.01
	var h_mat: StandardMaterial3D = _make_pbr(hair_col, 0.78, 0.04)

	if hair_style == "long_ponytail":
		# Cabello largo con rodete/coleta trasera (Cavani, Haaland)
		_add_acc_sphere(head_acc, Vector3(0.0, 0.14 * u, -0.02 * u), 0.118 * u, h_mat, Vector3(0.98, 0.90, 1.05))
		_add_acc_capsule(head_acc, Vector3(0.0, 0.05 * u, -0.145 * u), 0.036 * u, 0.16 * u, h_mat, Vector3(1.0, 1.0, 1.0), Vector3(-28.0, 0.0, 0.0))
	elif hair_style == "curls" or hair_style == "curls_blonde":
		# Rulos voluminosos (Vinícius Jr, Lamine Yamal)
		var tip_mat: StandardMaterial3D = _make_pbr(Color("#e5c158"), 0.72, 0.05) if hair_style == "curls_blonde" else h_mat
		var offsets: Array[Vector3] = [
			Vector3(0.0, 0.21 * u, 0.02 * u),
			Vector3(-0.065 * u, 0.19 * u, 0.01 * u),
			Vector3(0.065 * u, 0.19 * u, 0.01 * u),
			Vector3(-0.045 * u, 0.20 * u, -0.05 * u),
			Vector3(0.045 * u, 0.20 * u, -0.05 * u),
			Vector3(0.0, 0.18 * u, -0.08 * u)
		]
		for oi in range(offsets.size()):
			_add_acc_sphere(head_acc, offsets[oi], 0.052 * u, tip_mat if (oi < 3) else h_mat, Vector3(1.1, 0.9, 1.1))
	elif hair_style == "dibu_fade":
		# Peinado fade corto + icónica franja celeste-blanca-celeste del Dibu Martínez en el lateral izquierdo
		_add_acc_sphere(head_acc, Vector3(0.0, 0.175 * u, 0.005 * u), 0.112 * u, h_mat, Vector3(0.92, 0.72, 1.02))
		var sky_mat: StandardMaterial3D = _make_pbr(Color("#38bdf8"), 0.45, 0.05)
		var wht_mat: StandardMaterial3D = _make_pbr(Color("#f8fafc"), 0.45, 0.05)
		_add_acc_sphere(head_acc, Vector3(0.098 * u, 0.145 * u, 0.015 * u), 0.018 * u, sky_mat, Vector3(0.35, 0.55, 2.1))
		_add_acc_sphere(head_acc, Vector3(0.099 * u, 0.130 * u, 0.015 * u), 0.017 * u, wht_mat, Vector3(0.35, 0.45, 2.1))
		_add_acc_sphere(head_acc, Vector3(0.098 * u, 0.115 * u, 0.015 * u), 0.018 * u, sky_mat, Vector3(0.35, 0.55, 2.1))
	elif hair_style == "short":
		_add_acc_sphere(head_acc, Vector3(0.0, 0.172 * u, -0.005 * u), 0.114 * u, h_mat, Vector3(0.95, 0.78, 1.04))
	# "buzz" usa la cabeza natural rapada sin volumen extra

	if has_beard:
		var b_mat: StandardMaterial3D = _make_pbr(hair_col.lerp(Color("#1f1712"), 0.35), 0.86, 0.02)
		_add_acc_sphere(head_acc, Vector3(0.0, 0.032 * u, 0.048 * u), 0.072 * u, b_mat, Vector3(1.06, 0.66, 0.92))

static func _add_acc_sphere(parent: Node3D, pos: Vector3, r: float, mat: Material, sc: Vector3) -> void:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	m.mesh = s
	m.material_override = mat
	m.position = pos
	m.scale = sc
	parent.add_child(m)

static func _add_acc_capsule(parent: Node3D, pos: Vector3, r: float, h: float, mat: Material, sc: Vector3, rot_deg: Vector3) -> void:
	var m := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	m.mesh = c
	m.material_override = mat
	m.position = pos
	m.scale = sc
	m.rotation_degrees = rot_deg
	parent.add_child(m)

# Orienta un hueso del Skeleton3D para que su eje longitudinal (+Y local del hueso) apunte
# hacia target_dir_model (en espacio del personaje: +X=Izq, +Y=Arriba, +Z=Adelante).
# Esto evita por completo que los brazos se crucen por diferencias de ejes locales del rig.
static func aim_bone_model_dir(rig: Dictionary, bone_name: String, target_dir_model: Vector3, blend_t: float) -> void:
	if rig.is_empty():
		return
	var indices: Dictionary = rig["bone_indices"]
	if not indices.has(bone_name):
		return
	var sk: Skeleton3D = rig["skeleton"]
	var idx: int = int(indices[bone_name])
	var parent_idx: int = sk.get_bone_parent(idx)
	if parent_idx < 0:
		return

	var desired_model: Vector3 = target_dir_model.normalized()
	if desired_model.length_squared() < 0.001:
		return

	# Convertir dirección deseada desde espacio del modelo (Y-up, +Z frente) al espacio local del Skeleton3D (Blender Z-up, -Y frente)
	# En metarig (-90° en X): (x_m, y_m, z_m) -> (x_sk = x_m, y_sk = -z_m, z_sk = y_m)
	var desired_sk: Vector3 = Vector3(desired_model.x, -desired_model.z, desired_model.y).normalized()

	var parent_global_basis: Basis = sk.get_bone_global_pose(parent_idx).basis.orthonormalized()
	var desired_in_parent: Vector3 = (parent_global_basis.inverse() * desired_sk).normalized()

	var rest_basis: Basis = sk.get_bone_rest(idx).basis.orthonormalized()
	var rest_axis_in_parent: Vector3 = rest_basis.y.normalized()

	var delta_q: Quaternion = Quaternion(rest_axis_in_parent, desired_in_parent)
	var target_q: Quaternion = (delta_q * rest_basis.get_rotation_quaternion()).normalized()

	var cur_q: Quaternion = sk.get_bone_pose_rotation(idx)
	sk.set_bone_pose_rotation(idx, cur_q.slerp(target_q, clampf(blend_t, 0.0, 1.0)))

static func apply_pose_slerp(
	rig: Dictionary,
	bone_euler_offsets: Dictionary,
	bone_aim_dirs: Dictionary,
	blend_t: float
) -> void:
	if rig.is_empty():
		return
	var sk: Skeleton3D = rig["skeleton"]
	var indices: Dictionary = rig["bone_indices"]
	var rest_rots: Dictionary = rig["rest_rots"]
	var a: float = clampf(blend_t, 0.0, 1.0)

	# 1. Aplicar primero columna, cabeza y piernas (en orden jerárquico para que los padres queden actualizados)
	for bn in indices.keys():
		if bone_aim_dirs.has(bn):
			continue
		var idx: int = int(indices[bn])
		var base_q: Quaternion = rest_rots[bn]
		var target_q: Quaternion = base_q
		if bone_euler_offsets.has(bn):
			var eul: Vector3 = bone_euler_offsets[bn]
			target_q = (base_q * Quaternion.from_euler(eul)).normalized()
		var cur_q: Quaternion = sk.get_bone_pose_rotation(idx)
		sk.set_bone_pose_rotation(idx, cur_q.slerp(target_q, a))

	# 2. Aplicar orientación exacta en espacio del personaje a brazos y antebrazos (en orden padre -> hijo!)
	var aim_order: Array[String] = ["upper_arm.L", "forearm.L", "upper_arm.R", "forearm.R"]
	for bn in aim_order:
		if bone_aim_dirs.has(bn):
			aim_bone_model_dir(rig, bn, bone_aim_dirs[bn], a)
