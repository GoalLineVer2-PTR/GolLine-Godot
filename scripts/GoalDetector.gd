extends Node
class_name GoalDetector

signal history_loaded(shots: Array, latency_ms: int)
signal shot_saved_success()

const DEFAULT_BACKEND_URL: String = "https://goalline-backend.proudhill-07aab6b9.brazilsouth.azurecontainerapps.io"
const DEFAULT_API_KEY: String = "6c004a94d0a8e92195c09c26b9671cc282f5f1bf8fe42a7b4a06685bcf3bb6f6"
const CONFIG_PATH: String = "user://goalline_config.cfg"

const GOAL_HALF_WIDTH: float = 3.66
const GOAL_HEIGHT: float = 2.44
const BALL_RADIUS: float = 0.11
const GOAL_LINE_Z: float = 0.0

var backend_base_url: String = DEFAULT_BACKEND_URL
var api_key: String = DEFAULT_API_KEY
var api_disparos_url: String = DEFAULT_BACKEND_URL + "/api/Disparos"
var api_estado_var_url: String = DEFAULT_BACKEND_URL + "/api/EstadoVAR"

var http_post_disparo: HTTPRequest
var http_post_var: HTTPRequest
var http_get_history: HTTPRequest
var _get_start_ms: int = 0

static func resolve_backend_base_url() -> String:
	var env_url: String = OS.get_environment("GOALLINE_BACKEND_URL").strip_edges()
	if env_url != "":
		return env_url.trim_suffix("/")
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		var saved: String = str(cfg.get_value("network", "backend_url", DEFAULT_BACKEND_URL)).strip_edges()
		if saved != "":
			return saved.trim_suffix("/")
	return DEFAULT_BACKEND_URL

static func resolve_api_key() -> String:
	var env_key: String = OS.get_environment("GOALLINE_API_KEY").strip_edges()
	if env_key != "":
		return env_key
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		var saved: String = str(cfg.get_value("network", "api_key", DEFAULT_API_KEY)).strip_edges()
		if saved != "":
			return saved
	return DEFAULT_API_KEY

static func build_ws_url(base_http_url: String, path: String) -> String:
	var clean: String = base_http_url.strip_edges().trim_suffix("/")
	var ws_base: String = clean
	if clean.begins_with("https://"):
		ws_base = "wss://" + clean.substr(8)
	elif clean.begins_with("http://"):
		ws_base = "ws://" + clean.substr(7)
	var clean_path: String = path if path.begins_with("/") else "/" + path
	return ws_base + clean_path

func _ready() -> void:
	backend_base_url = resolve_backend_base_url()
	api_key = resolve_api_key()
	api_disparos_url = backend_base_url + "/api/Disparos"
	api_estado_var_url = backend_base_url + "/api/EstadoVAR"

	http_post_disparo = HTTPRequest.new()
	add_child(http_post_disparo)
	http_post_disparo.request_completed.connect(_on_post_disparo_completed)

	http_post_var = HTTPRequest.new()
	add_child(http_post_var)

	http_get_history = HTTPRequest.new()
	add_child(http_get_history)
	http_get_history.request_completed.connect(_on_get_history_completed)

func get_backend_base_url() -> String:
	return backend_base_url

func get_ws_url(path: String) -> String:
	var url: String = build_ws_url(backend_base_url, path)
	if api_key != "":
		var sep: String = "&" if url.contains("?") else "?"
		url += "%sapiKey=%s" % [sep, api_key.uri_encode()]
	return url

func _build_json_headers() -> PackedStringArray:
	var headers: PackedStringArray = PackedStringArray(["Content-Type: application/json"])
	if api_key != "":
		headers.append("X-Api-Key: " + api_key)
	return headers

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
	http_post_var.request(api_estado_var_url, _build_json_headers(), HTTPClient.METHOD_POST, body)

func send_disparo_to_backend(payload: Dictionary) -> void:
	if not http_post_disparo:
		return
	http_post_disparo.cancel_request()
	var body: String = JSON.stringify(payload)
	http_post_disparo.request(api_disparos_url, _build_json_headers(), HTTPClient.METHOD_POST, body)

func fetch_historial_mongodb() -> void:
	if not http_get_history:
		return
	http_get_history.cancel_request()
	_get_start_ms = Time.get_ticks_msec()
	http_get_history.request(api_disparos_url, PackedStringArray(), HTTPClient.METHOD_GET)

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
