extends Node
class_name GoalDetector

signal history_loaded(shots: Array, latency_ms: int)
signal shot_saved_success()

const API_DISPAROS_URL: String = "http://localhost:8080/api/Disparos"
const API_ESTADO_VAR_URL: String = "http://localhost:8080/api/EstadoVAR"

const GOAL_HALF_WIDTH: float = 3.66
const GOAL_HEIGHT: float = 2.44
const BALL_RADIUS: float = 0.11
const GOAL_LINE_Z: float = 0.0

var http_post_disparo: HTTPRequest
var http_post_var: HTTPRequest
var http_get_history: HTTPRequest
var _get_start_ms: int = 0

func _ready() -> void:
	http_post_disparo = HTTPRequest.new()
	add_child(http_post_disparo)
	http_post_disparo.request_completed.connect(_on_post_disparo_completed)

	http_post_var = HTTPRequest.new()
	add_child(http_post_var)

	http_get_history = HTTPRequest.new()
	add_child(http_get_history)
	http_get_history.request_completed.connect(_on_get_history_completed)

static func compute_goal_line_penetration_pct(ball_pos: Vector3) -> float:
	var front_edge: float = ball_pos.z - BALL_RADIUS
	if front_edge >= GOAL_LINE_Z:
		return 0.0
	var crossed_dist: float = GOAL_LINE_Z - front_edge
	var diameter: float = BALL_RADIUS * 2.0
	return clampf((crossed_dist / diameter) * 100.0, 0.0, 100.0)

static func is_full_goal_valid(ball_pos: Vector3) -> bool:
	var rear_edge_z: float = ball_pos.z + BALL_RADIUS
	var inside_posts_x: bool = ball_pos.x >= -(GOAL_HALF_WIDTH - BALL_RADIUS * 0.4) and ball_pos.x <= (GOAL_HALF_WIDTH - BALL_RADIUS * 0.4)
	var under_crossbar_y: bool = ball_pos.y <= (GOAL_HEIGHT - BALL_RADIUS * 0.3)
	return rear_edge_z <= GOAL_LINE_Z and inside_posts_x and under_crossbar_y

func post_estado_var(nuevo_estado: String) -> void:
	if not http_post_var:
		return
	http_post_var.cancel_request()
	var body: String = JSON.stringify({"estado": nuevo_estado})
	var headers: PackedStringArray = PackedStringArray(["Content-Type: application/json"])
	http_post_var.request(API_ESTADO_VAR_URL, headers, HTTPClient.METHOD_POST, body)

func send_disparo_to_backend(payload: Dictionary) -> void:
	if not http_post_disparo:
		return
	http_post_disparo.cancel_request()
	var body: String = JSON.stringify(payload)
	var headers: PackedStringArray = PackedStringArray(["Content-Type: application/json"])
	http_post_disparo.request(API_DISPAROS_URL, headers, HTTPClient.METHOD_POST, body)

func fetch_historial_mongodb() -> void:
	if not http_get_history:
		return
	http_get_history.cancel_request()
	_get_start_ms = Time.get_ticks_msec()
	http_get_history.request(API_DISPAROS_URL, PackedStringArray(), HTTPClient.METHOD_GET)

func _on_post_disparo_completed(_result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if response_code >= 200 and response_code < 300:
		shot_saved_success.emit()
		fetch_historial_mongodb()

func _on_get_history_completed(_result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var latency: int = Time.get_ticks_msec() - _get_start_ms
	if response_code >= 200 and response_code < 300:
		var text: String = body.get_string_from_utf8()
		var parsed = JSON.parse_string(text)
		if typeof(parsed) == TYPE_ARRAY:
			history_loaded.emit(parsed, latency)
