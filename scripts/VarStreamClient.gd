extends Node
class_name VarStreamClient

signal connection_state_changed(connected: bool)

const STREAM_WIDTH: int = 480
const STREAM_HEIGHT: int = 270
const JPEG_QUALITY: float = 0.68
const RECONNECT_INTERVAL: float = 2.5

# 4 canales VAR simultáneos:
# 0 = Ejecutor (main)
# 1 = Línea de Gol Lateral (varLeft / varRight)
# 2 = Cenital Hawk-Eye (topDown)
# 3 = Detrás del Arco / POV Arquero (behindNet / gkPov)
var slot_cam_keys: Array[String] = ["main", "varLeft", "topDown", "behindNet"]

var _controller: Node = null
var _ws_url: String = "wss://goalline-backend.proudhill-07aab6b9.brazilsouth.azurecontainerapps.io/ws/godot"
var _ws: WebSocketPeer = WebSocketPeer.new()
var _is_connected: bool = false
var _reconnect_timer: float = 0.0

var _viewports: Array[SubViewport] = []
var _vp_cameras: Array[Camera3D] = []

var _pending_capture_slot: int = -1
var _next_slot_idx: int = 0
var _frame_accum: float = 0.0
var _telemetry_accum: float = 0.0

func setup(controller: Node, ws_url: String) -> void:
	_controller = controller
	_ws_url = ws_url
	_build_subviewports()
	_connect_ws()

func _build_subviewports() -> void:
	for i in range(4):
		var vp := SubViewport.new()
		vp.name = "VarViewport_%d" % i
		vp.size = Vector2i(STREAM_WIDTH, STREAM_HEIGHT)
		vp.own_world_3d = false
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.transparent_bg = false
		add_child(vp)

		var cam := Camera3D.new()
		cam.name = "VarCam_%d" % i
		cam.current = true
		vp.add_child(cam)

		_viewports.append(vp)
		_vp_cameras.append(cam)

func _connect_ws() -> void:
	_ws = WebSocketPeer.new()
	_ws.outbound_buffer_size = 2 * 1024 * 1024
	_ws.inbound_buffer_size = 256 * 1024
	_ws.connect_to_url(_ws_url)

func is_stream_connected() -> bool:
	return _is_connected

func set_slot_camera(slot_idx: int, cam_key: String) -> void:
	if slot_idx < 0 or slot_idx >= slot_cam_keys.size():
		return
	slot_cam_keys[slot_idx] = cam_key

func is_using_camera(cam_key: String) -> bool:
	return _is_connected and slot_cam_keys.has(cam_key)

func _process(dt: float) -> void:
	if _controller == null:
		return

	_ws.poll()
	var state: int = _ws.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		if not _is_connected:
			_is_connected = true
			connection_state_changed.emit(true)
			_send_telemetry_packet()

		_read_incoming_commands()
		_process_streaming_pipeline(dt)
	elif state == WebSocketPeer.STATE_CLOSED:
		if _is_connected:
			_is_connected = false
			connection_state_changed.emit(false)
		_pending_capture_slot = -1
		_reconnect_timer += dt
		if _reconnect_timer >= RECONNECT_INTERVAL:
			_reconnect_timer = 0.0
			_connect_ws()

func _is_high_activity_mode() -> bool:
	var m: String = str(_controller.get("mode"))
	if m == "runup" or m == "shooting":
		return true
	if m == "replay" and bool(_controller.get("replay_playing")):
		return true
	return false

func _process_streaming_pipeline(dt: float) -> void:
	var active: bool = _is_high_activity_mode()

	# 1. Capturar el SubViewport que se solicitó renderizar en el frame anterior
	if _pending_capture_slot >= 0 and _pending_capture_slot < _viewports.size():
		_capture_and_send_slot(_pending_capture_slot)
		_pending_capture_slot = -1

	# 2. Programar el siguiente slot (round-robin: 1 cámara por ciclo para evitar picos de GPU)
	# Activo: ~14 FPS por cámara (intervalo ~0.018s por slot) | Reposo: ~2.5 FPS por cámara (~0.10s por slot)
	var slot_interval: float = 0.018 if active else 0.10
	_frame_accum += dt
	if _frame_accum >= slot_interval:
		_frame_accum = 0.0
		_request_slot_render(_next_slot_idx)
		_next_slot_idx = (_next_slot_idx + 1) % _viewports.size()

	# 3. Enviar paquete de telemetría GLT JSON
	var telemetry_interval: float = 0.05 if active else 0.25
	_telemetry_accum += dt
	if _telemetry_accum >= telemetry_interval:
		_telemetry_accum = 0.0
		_send_telemetry_packet()

func _request_slot_render(slot_idx: int) -> void:
	if not _controller.has_method("get_camera_by_key"):
		return
	var cam_key: String = slot_cam_keys[slot_idx]
	var src_cam: Camera3D = _controller.call("get_camera_by_key", cam_key)
	if src_cam == null:
		return

	var dst_cam: Camera3D = _vp_cameras[slot_idx]
	dst_cam.global_transform = src_cam.global_transform
	dst_cam.fov = src_cam.fov
	dst_cam.near = src_cam.near
	dst_cam.far = src_cam.far

	_viewports[slot_idx].render_target_update_mode = SubViewport.UPDATE_ONCE
	_pending_capture_slot = slot_idx

func _capture_and_send_slot(slot_idx: int) -> void:
	var tex: ViewportTexture = _viewports[slot_idx].get_texture()
	if tex == null:
		return
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return
	var jpg: PackedByteArray = img.save_jpg_to_buffer(JPEG_QUALITY)
	if jpg.is_empty():
		return

	var packet := PackedByteArray([slot_idx])
	packet.append_array(jpg)

	_ws.send(packet, WebSocketPeer.WRITE_MODE_BINARY)

func _send_telemetry_packet() -> void:
	if not _controller.has_method("build_var_telemetry_snapshot"):
		return
	var snap: Dictionary = _controller.call("build_var_telemetry_snapshot", slot_cam_keys)
	_ws.send_text(JSON.stringify(snap))

func _read_incoming_commands() -> void:
	while _ws.get_available_packet_count() > 0:
		var pkt: PackedByteArray = _ws.get_packet()
		if _ws.was_string_packet():
			var txt: String = pkt.get_string_from_utf8()
			var parsed = JSON.parse_string(txt)
			if typeof(parsed) == TYPE_DICTIONARY:
				_handle_remote_command(parsed)

func _handle_remote_command(cmd: Dictionary) -> void:
	var action: String = str(cmd.get("action", ""))
	if action == "":
		return

	if action == "switch_line_cam":
		var side: String = str(cmd.get("cam", "varLeft"))
		if side == "varLeft" or side == "varRight":
			set_slot_camera(1, side)
			_send_telemetry_packet()
		return

	if action == "switch_net_cam":
		var net_cam: String = str(cmd.get("cam", "behindNet"))
		if net_cam == "behindNet" or net_cam == "gkPov" or net_cam == "freeOrbit":
			set_slot_camera(3, net_cam)
			_send_telemetry_packet()
		return

	if _controller.has_method("handle_remote_var_command"):
		_controller.call("handle_remote_var_command", cmd)
		_send_telemetry_packet()
