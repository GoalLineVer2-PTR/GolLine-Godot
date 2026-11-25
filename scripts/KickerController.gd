extends Node3D
class_name KickerController

const HumanModelBuilderScript = preload("res://scripts/HumanModelBuilder.gd")

# Jugador Ejecutor 3D con malla humana orgánica continua (Character.fbx + Skeleton3D + manos reales)
# Estados: "ReadyStance" -> "RunUp" -> "KickStrike" -> "Reaction"

var root: Node3D
var model_pivot: Node3D
var rig: Dictionary = {}

var shirt_mat: StandardMaterial3D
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

var _cur_pivot_pos: Vector3 = Vector3.ZERO
var _cur_pivot_rot: Vector3 = Vector3.ZERO

static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func build_kicker() -> void:
	name = "Kicker3D"
	root = Node3D.new()
	# El ejecutor mira hacia -Z (hacia el arco en Z = 0.0), rotamos root 180° en Y
	root.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	root.position = START_POS
	add_child(root)

	model_pivot = Node3D.new()
	model_pivot.name = "KickerModelPivot"
	root.add_child(model_pivot)

	rig = HumanModelBuilderScript.build_human_character(1.78, false)
	if not rig.is_empty():
		model_pivot.add_child(rig["model_root"])
		var mats: Dictionary = rig["materials"]
		shirt_mat = mats.get("kit", null)
		sock_mat = mats.get("socks", null)

		num_back_lbl = Label3D.new()
		num_back_lbl.text = "MESSI\n10"
		num_back_lbl.font_size = 28
		num_back_lbl.outline_size = 7
		num_back_lbl.modulate = Color("#facc15")
		num_back_lbl.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		num_back_lbl.position = Vector3(0.0, 1.30, -0.155)
		model_pivot.add_child(num_back_lbl)

func apply_team_kit(team: Dictionary) -> void:
	if shirt_mat:
		var c: Color = team.get("shirt", Color("#38bdf8"))
		shirt_mat.albedo_color = c.lerp(Color.WHITE, 0.18)
	if sock_mat:
		sock_mat.albedo_color = team.get("socks", Color("#f8fafc")).lerp(Color.WHITE, 0.15)
	if num_back_lbl:
		num_back_lbl.text = "%s\n%s" % [str(team.get("kicker_name", "10")), str(team.get("kicker_num", "10"))]

	HumanModelBuilderScript.apply_player_likeness(
		rig,
		team.get("kicker_skin", Color("#f4cfb4")),
		team.get("kicker_hair_col", Color("#2a1e16")),
		str(team.get("kicker_hair_style", "short")),
		bool(team.get("kicker_beard", true)),
		float(team.get("kicker_height", 1.78))
	)

func reset_ready() -> void:
	anim_state = "ReadyStance"
	state_time = 0.0
	kick_impact_triggered = false
	kicker_pos = START_POS
	root.position = START_POS
	root.rotation_degrees = Vector3(0.0, 172.0, 0.0)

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
	state_time += dt
	var impact_now: bool = false

	var target_pivot_pos := Vector3.ZERO
	var target_pivot_rot := Vector3.ZERO
	var bones: Dictionary = {}
	var arm_aims: Dictionary = {}

	if anim_state == "ReadyStance":
		var breath: float = sin(state_time * 2.8)
		root.position = START_POS
		root.rotation_degrees = Vector3(0.0, 172.0, 0.0)
		target_pivot_pos = Vector3(0.0, -0.02 + breath * 0.012, 0.0)

		bones["spine.001"] = Vector3(0.08 + breath * 0.025, 0.0, 0.0)
		bones["spine.002"] = Vector3(0.06 + breath * 0.02, 0.0, 0.0)
		bones["spine.006"] = Vector3(0.08, -0.08, 0.0)

		# Brazos relajados a los costados (naturales, nunca pegados ni cruzados)
		arm_aims["upper_arm.L"] = Vector3(0.28, -0.92, 0.14)
		arm_aims["forearm.L"] = Vector3(0.18, -0.82, 0.36)
		arm_aims["upper_arm.R"] = Vector3(-0.28, -0.92, 0.14)
		arm_aims["forearm.R"] = Vector3(-0.18, -0.82, 0.36)

		bones["thigh.L"] = Vector3(-0.14, 0.0, 0.06)
		bones["shin.L"] = Vector3(0.18, 0.0, 0.0)
		bones["thigh.R"] = Vector3(0.10, 0.0, -0.06)
		bones["shin.R"] = Vector3(0.12, 0.0, 0.0)

	elif anim_state == "RunUp":
		var p: float = clampf(state_time / RUNUP_DURATION, 0.0, 1.0)
		var ease_p: float = p * p * (3.0 - 2.0 * p)
		kicker_pos = START_POS.lerp(STRIKE_POS, ease_p)
		root.position = kicker_pos
		root.rotation_degrees = Vector3(0.0, lerpf(172.0, 184.0, ease_p), 0.0)

		var stride: float = sin(p * PI * 3.0)
		var windup: float = _smoothstep(0.60, 1.0, p)

		target_pivot_pos = Vector3(0.0, absf(stride) * 0.065, 0.0)
		target_pivot_rot = Vector3(0.14, -windup * 0.22, -windup * 0.14)

		bones["spine.001"] = Vector3(0.16, -windup * 0.18, -windup * 0.08)
		bones["spine.002"] = Vector3(0.10, -windup * 0.18, 0.0)
		bones["spine.006"] = Vector3(0.12, 0.08, 0.0)

		# Brazos de carrera y equilibrio abiertos hacia afuera
		arm_aims["upper_arm.L"] = Vector3(0.55 + windup * 0.35, -0.55 + windup * 0.35, -stride * 0.35 + 0.20)
		arm_aims["forearm.L"] = Vector3(0.45 + windup * 0.30, -0.15 + windup * 0.25, 0.72)
		arm_aims["upper_arm.R"] = Vector3(-0.42, -0.75, stride * 0.35 - 0.15)
		arm_aims["forearm.R"] = Vector3(-0.35, -0.35, 0.65)

		bones["thigh.L"] = Vector3(-0.22 + stride * 0.48 * (1.0 - windup) - 0.25 * windup, 0.0, 0.06)
		bones["shin.L"] = Vector3(0.28 + maxf(0.0, -stride) * 0.55 * (1.0 - windup) + 0.32 * windup, 0.0, 0.0)
		bones["thigh.R"] = Vector3(-0.22 - stride * 0.48 * (1.0 - windup) + 0.88 * windup, 0.0, -0.06)
		bones["shin.R"] = Vector3(0.28 + maxf(0.0, stride) * 0.55 * (1.0 - windup) + 1.05 * windup, 0.0, 0.0)

		if p >= 1.0:
			anim_state = "KickStrike"
			state_time = 0.0

	elif anim_state == "KickStrike":
		var strike_dur: float = 0.34
		var p: float = clampf(state_time / strike_dur, 0.0, 1.0)
		var swing: float = _smoothstep(0.0, 0.45, p)
		var follow: float = _smoothstep(0.38, 1.0, p)

		if not kick_impact_triggered and p >= 0.22:
			kick_impact_triggered = true
			impact_now = true

		root.position = STRIKE_POS + Vector3(0.0, 0.0, -follow * 0.28)
		root.rotation_degrees = Vector3(0.0, 184.0 + swing * 12.0, 0.0)
		target_pivot_pos = Vector3(0.0, -0.03 + sin(p * PI) * 0.04, 0.0)
		target_pivot_rot = Vector3(lerpf(0.14, -0.10, swing), lerpf(-0.22, 0.32, swing), lerpf(-0.14, -0.22, swing))

		bones["spine.001"] = Vector3(lerpf(0.16, -0.06, swing), lerpf(-0.18, 0.28, swing), -0.12)
		bones["spine.002"] = Vector3(0.06, lerpf(-0.18, 0.25, swing), -0.08)
		bones["spine.006"] = Vector3(-0.08, -0.18 * swing, 0.0)

		arm_aims["upper_arm.L"] = Vector3(0.85, -0.10, -0.25)
		arm_aims["forearm.L"] = Vector3(0.75, 0.15, 0.25)
		arm_aims["upper_arm.R"] = Vector3(-0.45, -0.55 + swing * 0.45, 0.55)
		arm_aims["forearm.R"] = Vector3(-0.30, -0.10 + swing * 0.50, 0.78)

		bones["thigh.L"] = Vector3(-0.26, 0.0, 0.08)
		bones["shin.L"] = Vector3(0.34, 0.0, 0.0)
		bones["thigh.R"] = Vector3(lerpf(0.88, -1.18, swing), 0.0, -0.12)
		bones["shin.R"] = Vector3(lerpf(1.05, 0.14, swing), 0.0, 0.0)

	elif anim_state == "Reaction":
		var p: float = _smoothstep(0.0, 0.42, state_time)
		if last_shot_was_goal:
			# Festejo unificado para TODOS los ejecutores: alzando ambos brazos al cielo
			var joy_bounce: float = absf(sin(state_time * 4.5)) * 0.08 * p
			target_pivot_pos = Vector3(0.0, joy_bounce, 0.0)
			bones["spine.001"] = Vector3(-0.06 * p, 0.0, 0.0)
			bones["spine.002"] = Vector3(-0.08 * p, 0.0, 0.0)
			bones["spine.006"] = Vector3(-0.22 * p, 0.0, 0.0)

			arm_aims["upper_arm.L"] = Vector3(0.28, -0.92, 0.14).lerp(Vector3(0.45, 0.88, 0.18), p)
			arm_aims["forearm.L"] = Vector3(0.18, -0.82, 0.36).lerp(Vector3(0.32, 0.94, 0.14), p)
			arm_aims["upper_arm.R"] = Vector3(-0.28, -0.92, 0.14).lerp(Vector3(-0.45, 0.88, 0.18), p)
			arm_aims["forearm.R"] = Vector3(-0.18, -0.82, 0.36).lerp(Vector3(-0.32, 0.94, 0.14), p)
		else:
			# Lamento natural (brazos en jarra / cabeza gacha)
			target_pivot_pos = Vector3(0.0, -0.04 * p, 0.0)
			bones["spine.001"] = Vector3(0.20 * p, 0.0, 0.0)
			bones["spine.006"] = Vector3(0.26 * p, 0.0, 0.0)
			arm_aims["upper_arm.L"] = Vector3(0.65, -0.55, 0.25)
			arm_aims["forearm.L"] = Vector3(-0.10, -0.45, 0.55)
			arm_aims["upper_arm.R"] = Vector3(-0.65, -0.55, 0.25)
			arm_aims["forearm.R"] = Vector3(0.10, -0.45, 0.55)

	var alpha: float = 1.0 - exp(-16.0 * dt)
	_cur_pivot_pos = _cur_pivot_pos.lerp(target_pivot_pos, alpha)
	_cur_pivot_rot = _cur_pivot_rot.lerp(target_pivot_rot, alpha)
	model_pivot.position = _cur_pivot_pos
	model_pivot.rotation = _cur_pivot_rot

	HumanModelBuilderScript.apply_pose_slerp(rig, bones, arm_aims, alpha)
	return impact_now
