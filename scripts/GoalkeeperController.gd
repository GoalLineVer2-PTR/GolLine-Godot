extends Node3D
class_name GoalkeeperController

const HumanModelBuilderScript = preload("res://scripts/HumanModelBuilder.gd")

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
var model_pivot: Node3D
var rig: Dictionary = {}

# BoneAttachment3D mapeados a los huesos reales del Skeleton3D (para colliders y POV)
var pelvis: Node3D
var torso: Node3D
var head: Node3D
var left_shoulder: Node3D
var right_shoulder: Node3D
var left_forearm: Node3D
var right_forearm: Node3D
var left_glove: Node3D
var right_glove: Node3D
var left_foot: Node3D
var right_foot: Node3D

# Materiales PBR tintables por equipo
var kit_mat: StandardMaterial3D
var sock_mat: StandardMaterial3D
var glove_mat: StandardMaterial3D
var num_front_lbl: Label3D
var num_back_lbl: Label3D
var is_dibu_character: bool = false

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

var _cur_pivot_pos: Vector3 = Vector3.ZERO
var _cur_pivot_rot: Vector3 = Vector3.ZERO
var _last_anim_name: String = "IdleAlert"

static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func build_articulated_goalkeeper() -> void:
	name = "ArticulatedGoalkeeper"
	root = Node3D.new()
	root.name = "GKRoot"
	add_child(root)

	model_pivot = Node3D.new()
	model_pivot.name = "GKModelPivot"
	root.add_child(model_pivot)

	rig = HumanModelBuilderScript.build_human_character(1.92, true)
	if not rig.is_empty():
		model_pivot.add_child(rig["model_root"])
		var mats: Dictionary = rig["materials"]
		kit_mat = mats.get("kit", null)
		sock_mat = mats.get("socks", null)
		glove_mat = mats.get("gloaves", null)

		var att: Dictionary = rig["attachments"]
		pelvis = att.get("spine", model_pivot)
		torso = att.get("spine.002", model_pivot)
		head = att.get("spine.006", model_pivot)
		left_shoulder = att.get("upper_arm.L", model_pivot)
		right_shoulder = att.get("upper_arm.R", model_pivot)
		left_forearm = att.get("forearm.L", model_pivot)
		right_forearm = att.get("forearm.R", model_pivot)
		left_glove = att.get("hand.L", model_pivot)
		right_glove = att.get("hand.R", model_pivot)
		left_foot = att.get("foot.L", model_pivot)
		right_foot = att.get("foot.R", model_pivot)

		num_front_lbl = Label3D.new()
		num_front_lbl.text = "23"
		num_front_lbl.font_size = 38
		num_front_lbl.outline_size = 8
		num_front_lbl.modulate = Color("#facc15")
		num_front_lbl.position = Vector3(0.0, 1.32, 0.165)
		model_pivot.add_child(num_front_lbl)

		num_back_lbl = Label3D.new()
		num_back_lbl.text = "D. MARTÍNEZ\n23"
		num_back_lbl.font_size = 24
		num_back_lbl.outline_size = 7
		num_back_lbl.modulate = Color("#facc15")
		num_back_lbl.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		num_back_lbl.position = Vector3(0.0, 1.38, -0.165)
		model_pivot.add_child(num_back_lbl)
	else:
		pelvis = model_pivot
		torso = model_pivot
		head = model_pivot
		left_shoulder = model_pivot
		right_shoulder = model_pivot
		left_forearm = model_pivot
		right_forearm = model_pivot
		left_glove = model_pivot
		right_glove = model_pivot
		left_foot = model_pivot
		right_foot = model_pivot

func apply_team_kit(team: Dictionary) -> void:
	if kit_mat:
		var base_c: Color = team.get("gk_shirt", Color("#059669"))
		kit_mat.albedo_color = base_c.lerp(Color.WHITE, 0.18)
	if sock_mat:
		sock_mat.albedo_color = team.get("gk_shirt", Color("#065f46")).lerp(Color.WHITE, 0.15)
	if glove_mat:
		glove_mat.albedo_color = team.get("gk_gloves", Color("#ff5a1f")).lerp(Color.WHITE, 0.18)
	var gnum: String = str(team.get("gk_num", "1"))
	var gname: String = str(team.get("gk_name", "ARQUERO"))
	is_dibu_character = gname.contains("MART") or str(team.get("id", "")) == "argentina"
	if num_front_lbl: num_front_lbl.text = gnum
	if num_back_lbl: num_back_lbl.text = "%s\n%s" % [gname, gnum]

	HumanModelBuilderScript.apply_player_likeness(
		rig,
		team.get("gk_skin", Color("#efd0b6")),
		team.get("gk_hair_col", Color("#1c1714")),
		str(team.get("gk_hair_style", "short")),
		bool(team.get("gk_beard", true)),
		float(team.get("gk_height", 1.92))
	)

func enforce_ground_clearance() -> void:
	var nodes: Array[Node3D] = [left_foot, right_foot, pelvis, torso, head, left_forearm, right_forearm, left_glove, right_glove]
	var min_hs: Array[float] = [0.04, 0.04, 0.18, 0.20, 0.16, 0.09, 0.09, 0.08, 0.08]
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

	var dx_ball: float = ball_pos.x - root_pos.x
	var dz_ball: float = maxf(0.8, ball_pos.z - root_pos.z)
	var yaw_look: float = clampf(atan2(dx_ball, dz_ball) * 0.65, -0.55, 0.55)

	var target_pivot_pos := Vector3.ZERO
	var target_pivot_rot := Vector3.ZERO
	var bones: Dictionary = {}
	var arm_aims: Dictionary = {}

	if anim_name == "IdleAlert":
		var dibu_mode: bool = (difficulty == "elite" or is_dibu_character) and is_live_idle
		var breath: float = sin(t_norm * 3.1)
		var bounce: float = sin(t_norm * (6.6 if dibu_mode else 5.2))
		var sway: float = sin(t_norm * (2.8 if dibu_mode else 2.0)) * (0.20 if dibu_mode else 0.07)

		target_pivot_pos = Vector3(sway, -0.05 + bounce * 0.024, 0.0)
		target_pivot_rot = Vector3(0.0, yaw_look * 0.22, -sway * 0.16)

		if dibu_mode:
			# ANIMACIÓN DIBU MARTÍNEZ EN LA LÍNEA:
			# Alterna entre su clásico bailecito de hombros con brazos abiertos y señalar el palo
			var shimmy: float = sin(t_norm * 10.5)
			var cycle_phase: float = fmod(t_norm, 5.0)

			bones["spine.001"] = Vector3(0.14 + breath * 0.03, yaw_look * 0.16, -sway * 0.22)
			bones["spine.002"] = Vector3(0.10, yaw_look * 0.20 + shimmy * 0.10, shimmy * 0.14)
			bones["spine.006"] = Vector3(-0.12, yaw_look * 0.45, -shimmy * 0.08)

			if cycle_phase > 3.2:
				# Señala el palo izquierdo (+X) desafiando al pateador ("Mirá que te como")
				arm_aims["upper_arm.L"] = Vector3(0.95, 0.18, 0.28)
				arm_aims["forearm.L"] = Vector3(0.96, 0.22, 0.20)
				arm_aims["upper_arm.R"] = Vector3(-0.72, -0.45, 0.52)
				arm_aims["forearm.R"] = Vector3(-0.35, 0.10, 0.90)
			else:
				# Guardia ancha intimidante + bailecito de hombros del Dibu (brazos SIEMPRE abiertos hacia afuera)
				arm_aims["upper_arm.L"] = Vector3(0.86, 0.08 + shimmy * 0.22, 0.45)
				arm_aims["forearm.L"] = Vector3(0.68, 0.52 + shimmy * 0.25, 0.52)
				arm_aims["upper_arm.R"] = Vector3(-0.86, 0.08 - shimmy * 0.22, 0.45)
				arm_aims["forearm.R"] = Vector3(-0.68, 0.52 - shimmy * 0.25, 0.52)
		else:
			# Guardia clásica de arquero: brazos abiertos hacia afuera y manos al frente (NUNCA cruzados)
			var pulse: float = cos(t_norm * 5.2) * 0.08
			bones["spine.001"] = Vector3(0.16 + breath * 0.03, yaw_look * 0.15, -sway * 0.20)
			bones["spine.002"] = Vector3(0.12, yaw_look * 0.18, 0.0)
			bones["spine.006"] = Vector3(-0.14, yaw_look * 0.42, 0.0)

			arm_aims["upper_arm.L"] = Vector3(0.68, -0.52 + pulse, 0.52)
			arm_aims["forearm.L"] = Vector3(0.32, 0.20 + pulse, 0.92)
			arm_aims["upper_arm.R"] = Vector3(-0.68, -0.52 + pulse, 0.52)
			arm_aims["forearm.R"] = Vector3(-0.32, 0.20 + pulse, 0.92)

		var knee_b: float = 0.34 - bounce * 0.06
		bones["thigh.L"] = Vector3(-0.26 + bounce * 0.04, 0.0, 0.10)
		bones["shin.L"] = Vector3(knee_b, 0.0, 0.0)
		bones["foot.L"] = Vector3(-0.10, 0.0, 0.0)
		bones["thigh.R"] = Vector3(-0.26 + bounce * 0.04, 0.0, -0.10)
		bones["shin.R"] = Vector3(knee_b, 0.0, 0.0)
		bones["foot.R"] = Vector3(-0.10, 0.0, 0.0)

	elif anim_name == "SideStep":
		var p: float = clampf(t_norm, 0.0, 1.0)
		var step_wave: float = sin(p * PI * 2.5)
		var hop: float = absf(step_wave) * 0.055
		target_pivot_pos = Vector3(0.0, -0.04 + hop, 0.05)
		target_pivot_rot = Vector3(0.0, yaw_look * 0.25, -step_wave * 0.08)

		var lift: float = lerpf(0.05, 0.72, clampf(target_y / 1.9, 0.0, 1.0))
		bones["spine.001"] = Vector3(0.14, step_wave * 0.08, 0.0)
		bones["spine.002"] = Vector3(0.10, yaw_look * 0.25, -step_wave * 0.06)
		bones["spine.006"] = Vector3(-0.14, yaw_look * 0.45, 0.0)

		arm_aims["upper_arm.L"] = Vector3(0.60, lift - 0.15, 0.75)
		arm_aims["forearm.L"] = Vector3(0.28, lift + 0.20, 0.90)
		arm_aims["upper_arm.R"] = Vector3(-0.60, lift - 0.15, 0.75)
		arm_aims["forearm.R"] = Vector3(-0.28, lift + 0.20, 0.90)

		bones["thigh.L"] = Vector3(-0.24 + step_wave * 0.22, 0.0, 0.14)
		bones["shin.L"] = Vector3(0.38 + maxf(0.0, -step_wave) * 0.28, 0.0, 0.0)
		bones["thigh.R"] = Vector3(-0.24 - step_wave * 0.22, 0.0, -0.14)
		bones["shin.R"] = Vector3(0.38 + maxf(0.0, step_wave) * 0.28, 0.0, 0.0)

	elif anim_name == "PunchHighCenter":
		var p: float = clampf(t_norm, 0.0, 1.0)
		var prep: float = _smoothstep(0.0, 0.12, p) * (1.0 - _smoothstep(0.12, 0.24, p))
		var air_arc: float = sin(_smoothstep(0.10, 0.72, p) * PI)
		var reach: float = _smoothstep(0.10, 0.42, p) * (1.0 - _smoothstep(0.56, 0.92, p))
		var land: float = sin(_smoothstep(0.70, 1.0, p) * PI)

		target_pivot_pos = Vector3(0.0, air_arc * 0.78 - prep * 0.14 - land * 0.14, reach * 0.12)
		target_pivot_rot = Vector3(-0.08 * reach, yaw_look * 0.20, 0.0)

		bones["spine.001"] = Vector3(-0.10 * reach + (prep + land) * 0.22, 0.0, 0.0)
		bones["spine.002"] = Vector3(-0.12 * reach + (prep + land) * 0.16, 0.0, 0.0)
		bones["spine.006"] = Vector3(-0.34 * reach, yaw_look * 0.35, 0.0)

		# Brazos extendidos limpiamente hacia arriba al travesaño
		arm_aims["upper_arm.L"] = Vector3(0.30, 0.92, 0.28).lerp(Vector3(0.68, -0.45, 0.55), 1.0 - reach)
		arm_aims["forearm.L"] = Vector3(0.20, 0.95, 0.22).lerp(Vector3(0.32, 0.20, 0.92), 1.0 - reach)
		arm_aims["upper_arm.R"] = Vector3(-0.30, 0.92, 0.28).lerp(Vector3(-0.68, -0.45, 0.55), 1.0 - reach)
		arm_aims["forearm.R"] = Vector3(-0.20, 0.95, 0.22).lerp(Vector3(-0.32, 0.20, 0.92), 1.0 - reach)

		bones["thigh.R"] = Vector3(lerpf(-0.28, -1.05, reach) - (prep + land) * 0.35, 0.0, -0.08)
		bones["shin.R"] = Vector3(lerpf(0.38, 1.25, reach) + (prep + land) * 0.45, 0.0, 0.0)
		bones["thigh.L"] = Vector3(lerpf(-0.28, -0.14, reach) - (prep + land) * 0.35, 0.0, 0.08)
		bones["shin.L"] = Vector3(lerpf(0.38, 0.20, reach) + (prep + land) * 0.45, 0.0, 0.0)

	else:
		# Vuelo lateral orgánico con brazos orientados limpiamente hacia el lado de la atajada
		var p: float = clampf(t_norm, 0.0, 1.0)
		var is_left_keeper: bool = anim_name.contains("Left") or (anim_name == "SaveOnLine" and target_x > 0.0)
		var dir: float = -1.0 if is_left_keeper else 1.0
		var side_x: float = 1.0 if is_left_keeper else -1.0
		var is_high: bool = anim_name.contains("High")
		var is_low: bool = anim_name.contains("Low")

		var prep_env: float = _smoothstep(0.0, 0.10, p) * (1.0 - _smoothstep(0.10, 0.22, p))
		var flight_env: float = _smoothstep(0.06, 0.42, p) * (1.0 - _smoothstep(0.56, 0.88, p))
		var cushion_env: float = _smoothstep(0.48, 0.68, p) * (1.0 - _smoothstep(0.76, 1.0, p))
		var recovery_env: float = _smoothstep(0.72, 1.0, p)

		var celebrate_dibu: bool = saved_by_keeper and recovery_env > 0.18

		var apex_y: float = 0.64 if is_high else (0.08 if is_low else 0.34)
		var lift_y: float = apex_y * sin(_smoothstep(0.08, 0.68, p) * PI) - prep_env * 0.14 - cushion_env * 0.18
		var fwd_z: float = 0.0 if anim_name == "SaveOnLine" else (flight_env * 0.16 + recovery_env * 0.08)

		var max_tilt: float = 1.22 if is_low else (0.96 if is_high else 1.12)
		var tilt: float = max_tilt * flight_env + 0.58 * cushion_env * (1.0 - recovery_env * 0.90)
		if celebrate_dibu:
			tilt *= (1.0 - recovery_env)

		target_pivot_pos = Vector3(0.0, lift_y if not celebrate_dibu else 0.0, fwd_z)
		target_pivot_rot = Vector3(0.06 * flight_env, -dir * 0.16 * flight_env, dir * tilt)

		if celebrate_dibu:
			# CLÁSICO BAILECITO DE HOMBROS DEL DIBU MARTÍNEZ AL ATAJAR UN PENAL
			var dance: float = sin(recovery_env * PI * 4.5)
			bones["spine.001"] = Vector3(0.05, dance * 0.18, dance * 0.12)
			bones["spine.002"] = Vector3(-0.04, -dance * 0.20, -dance * 0.16)
			bones["spine.006"] = Vector3(-0.10, dance * 0.25, 0.0)
			arm_aims["upper_arm.L"] = Vector3(0.95, 0.15 + dance * 0.28, 0.22)
			arm_aims["forearm.L"] = Vector3(0.45, 0.88 + dance * 0.15, 0.25)
			arm_aims["upper_arm.R"] = Vector3(-0.95, 0.15 - dance * 0.28, 0.22)
			arm_aims["forearm.R"] = Vector3(-0.45, 0.88 - dance * 0.15, 0.25)
		else:
			bones["spine.001"] = Vector3(0.10 + cushion_env * 0.18, -dir * 0.14 * flight_env, -dir * 0.10 * flight_env)
			bones["spine.002"] = Vector3(0.06 + cushion_env * 0.14, -dir * 0.16 * flight_env, -dir * 0.12 * flight_env)
			bones["spine.006"] = Vector3(-0.16 * flight_env, yaw_look * 0.45, -dir * tilt * 0.22)

			# Como model_pivot ya está inclinado ~60° hacia side_x, en espacio local del cuerpo
			# apuntar los brazos hacia ARRIBA (+Y) y ligeramente hacia side_x los extiende directo hacia la pelota!
			var reach_y: float = 0.94 if is_high else (0.82 if is_low else 0.90)
			var idle_l_u := Vector3(0.68, -0.50, 0.52)
			var idle_l_f := Vector3(0.32, 0.20, 0.92)
			var idle_r_u := Vector3(-0.68, -0.50, 0.52)
			var idle_r_f := Vector3(-0.32, 0.20, 0.92)

			var dive_l_u := Vector3(0.28 if is_left_keeper else 0.12, reach_y, 0.22)
			var dive_l_f := Vector3(0.22 if is_left_keeper else 0.08, reach_y, 0.26)
			var dive_r_u := Vector3(-0.12 if is_left_keeper else -0.28, reach_y, 0.22)
			var dive_r_f := Vector3(-0.08 if is_left_keeper else -0.22, reach_y, 0.26)

			arm_aims["upper_arm.L"] = idle_l_u.lerp(dive_l_u, flight_env)
			arm_aims["forearm.L"] = idle_l_f.lerp(dive_l_f, flight_env)
			arm_aims["upper_arm.R"] = idle_r_u.lerp(dive_r_u, flight_env)
			arm_aims["forearm.R"] = idle_r_f.lerp(dive_r_f, flight_env)

		if is_left_keeper:
			bones["thigh.L"] = Vector3(-0.18 * flight_env - 0.45 * cushion_env - 0.35 * prep_env, 0.0, 0.14)
			bones["shin.L"] = Vector3(0.22 * flight_env + 0.85 * cushion_env + 0.55 * prep_env, 0.0, 0.0)
			bones["thigh.R"] = Vector3(-0.62 * flight_env - 0.42 * cushion_env - 0.35 * prep_env, 0.0, -0.22)
			bones["shin.R"] = Vector3(0.95 * flight_env + 0.72 * cushion_env + 0.55 * prep_env, 0.0, 0.0)
		else:
			bones["thigh.R"] = Vector3(-0.18 * flight_env - 0.45 * cushion_env - 0.35 * prep_env, 0.0, -0.14)
			bones["shin.R"] = Vector3(0.22 * flight_env + 0.85 * cushion_env + 0.55 * prep_env, 0.0, 0.0)
			bones["thigh.L"] = Vector3(-0.62 * flight_env - 0.42 * cushion_env - 0.35 * prep_env, 0.0, 0.22)
			bones["shin.L"] = Vector3(0.95 * flight_env + 0.72 * cushion_env + 0.55 * prep_env, 0.0, 0.0)

	var state_changed: bool = (anim_name != _last_anim_name)
	_last_anim_name = anim_name
	var blend_alpha: float = 0.22 if is_live_idle else (0.28 if state_changed else 0.42)

	_cur_pivot_pos = _cur_pivot_pos.lerp(target_pivot_pos, blend_alpha)
	_cur_pivot_rot = _cur_pivot_rot.lerp(target_pivot_rot, blend_alpha)
	model_pivot.position = _cur_pivot_pos
	model_pivot.rotation = _cur_pivot_rot

	HumanModelBuilderScript.apply_pose_slerp(rig, bones, arm_aims, blend_alpha)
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

	var est_speed: float = 11.0 / maxf(0.15, est_flight_time)
	var total_magnus: float = clampf(0.5 * (spin_y * est_speed * 0.08) * est_flight_time * est_flight_time, -1.6, 1.6)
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
		{"center": torso.global_position, "radius": 0.30 * b_mult, "part": "Torso Arquero"},
		{"center": pelvis.global_position, "radius": 0.25 * b_mult, "part": "Cadera Arquero"},
		{"center": head.global_position, "radius": 0.18 * b_mult, "part": "Cabeza Arquero"}
	]
