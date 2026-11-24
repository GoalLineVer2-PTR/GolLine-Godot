extends Control
class_name RefereeWatchUI

# Smartwatch Oficial FIFA GLT (Estilo Hublot Referee) con correas, bisel metálico,
# pantalla OLED circular, anillo LED radar animado y vibración física al cantar ¡GOL!

var watch_state: String = "idle" # "idle", "gol", "nogol"
var main_text: String = "ESPERANDO"
var sub_text: String = "GLT 240Hz"
var anim_time: float = 0.0
var shake_timer: float = 0.0
var base_pos: Vector2 = Vector2.ZERO

var lbl_header: Label
var lbl_main: Label
var lbl_sub: Label

func _ready() -> void:
	custom_minimum_size = Vector2(148, 184)
	size = Vector2(148, 184)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	lbl_header = Label.new()
	lbl_header.text = "FIFA GLT"
	lbl_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_header.position = Vector2(18, 52)
	lbl_header.size = Vector2(112, 18)
	lbl_header.add_theme_font_size_override("font_size", 10)
	lbl_header.modulate = Color("#94a3b8")
	add_child(lbl_header)

	lbl_main = Label.new()
	lbl_main.text = "ESPERANDO"
	lbl_main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_main.position = Vector2(14, 74)
	lbl_main.size = Vector2(120, 30)
	lbl_main.add_theme_font_size_override("font_size", 17)
	lbl_main.modulate = Color("#38bdf8")
	add_child(lbl_main)

	lbl_sub = Label.new()
	lbl_sub.text = "SENSOR 240Hz"
	lbl_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_sub.position = Vector2(16, 104)
	lbl_sub.size = Vector2(116, 20)
	lbl_sub.add_theme_font_size_override("font_size", 10)
	lbl_sub.modulate = Color("#e2e8f0")
	add_child(lbl_sub)

func set_watch_state(nuevo_estado: String, detalle: String) -> void:
	watch_state = nuevo_estado
	sub_text = detalle
	if nuevo_estado == "gol":
		main_text = "¡GOL!"
		lbl_main.add_theme_font_size_override("font_size", 24)
		lbl_main.modulate = Color("#ffffff")
		lbl_header.text = "⚽ CONFIRMADO"
		lbl_header.modulate = Color("#dcfce7")
		shake_timer = 0.95 # Vibración háptica en muñeca
	elif nuevo_estado == "nogol":
		main_text = "NO GOL"
		lbl_main.add_theme_font_size_override("font_size", 20)
		lbl_main.modulate = Color("#ffffff")
		lbl_header.text = "✖ RECHAZADO"
		lbl_header.modulate = Color("#fee2e2")
		shake_timer = 0.35
	else:
		main_text = "ESPERANDO"
		lbl_main.add_theme_font_size_override("font_size", 15)
		lbl_main.modulate = Color("#38bdf8")
		lbl_header.text = "FIFA GLT"
		lbl_header.modulate = Color("#94a3b8")
		shake_timer = 0.0

	if lbl_main:
		lbl_main.text = main_text
	if lbl_sub:
		lbl_sub.text = sub_text
	queue_redraw()

func _process(dt: float) -> void:
	anim_time += dt
	if shake_timer > 0.0:
		shake_timer = maxf(0.0, shake_timer - dt)
		var amp: float = 4.5 * (shake_timer / 0.95)
		position = base_pos + Vector2(sin(anim_time * 68.0) * amp, cos(anim_time * 54.0) * amp * 0.5)
	else:
		if base_pos != Vector2.ZERO:
			position = base_pos
	queue_redraw()

func _draw() -> void:
	var c: Vector2 = Vector2(74.0, 92.0)

	# 1. Correas deportivas negras con textura acanalada (superior e inferior)
	var strap_col: Color = Color("#0f172a")
	var strap_rib: Color = Color("#1e293b")
	draw_rect(Rect2(c.x - 27.0, 4.0, 54.0, 42.0), strap_col, true)
	draw_rect(Rect2(c.x - 27.0, 138.0, 54.0, 42.0), strap_col, true)
	for i in range(4):
		draw_rect(Rect2(c.x - 23.0, 10.0 + float(i) * 8.0, 46.0, 3.0), strap_rib, true)
		draw_rect(Rect2(c.x - 23.0, 144.0 + float(i) * 8.0, 46.0, 3.0), strap_rib, true)

	# Pernos metálicos de sujeción (lugs)
	var lug_col: Color = Color("#475569")
	draw_rect(Rect2(c.x - 32.0, 36.0, 64.0, 10.0), lug_col, true)
	draw_rect(Rect2(c.x - 32.0, 138.0, 64.0, 10.0), lug_col, true)

	# Corona / botón físico lateral derecho de titanio
	draw_rect(Rect2(c.x + 58.0, c.y - 11.0, 10.0, 22.0), Color("#64748b"), true)
	draw_rect(Rect2(c.x + 65.0, c.y - 8.0, 4.0, 16.0), Color("#cbd5e1"), true)

	# 2. Sombra suave bajo la caja del reloj
	draw_circle(c + Vector2(2, 4), 63.0, Color(0, 0, 0, 0.45))

	# 3. Caja externa de titanio y bisel metálico pulido
	draw_circle(c, 62.0, Color("#1e293b"))
	draw_arc(c, 61.0, 0.0, TAU, 48, Color("#94a3b8"), 2.5, true)
	draw_circle(c, 56.0, Color("#0b1120"))

	# 12 Marcas horarias metálicas en el bisel
	for h in range(12):
		var ang: float = float(h) * (TAU / 12.0)
		var p1: Vector2 = c + Vector2(cos(ang), sin(ang)) * 55.5
		var p2: Vector2 = c + Vector2(cos(ang), sin(ang)) * 60.0
		draw_line(p1, p2, Color("#cbd5e1"), 2.0 if h % 3 == 0 else 1.2, true)

	# 4. Fondo de Pantalla OLED circular según el estado
	var screen_bg: Color = Color("#071324")
	var ring_col: Color = Color("#38bdf8")
	if watch_state == "gol":
		var pulse: float = 0.5 + 0.5 * sin(anim_time * 12.0)
		screen_bg = Color("#059669").lerp(Color("#10b981"), pulse)
		ring_col = Color("#86efac")
	elif watch_state == "nogol":
		var pulse_r: float = 0.5 + 0.5 * sin(anim_time * 9.0)
		screen_bg = Color("#991b1b").lerp(Color("#dc2626"), pulse_r)
		ring_col = Color("#fca5a5")

	draw_circle(c, 52.0, screen_bg)

	# 5. Anillo LED perimetral animado (radar giratorio en ESPERANDO, anillo sólido brillante en GOL/NO GOL)
	if watch_state == "idle":
		draw_arc(c, 49.0, 0.0, TAU, 48, Color(0.22, 0.74, 0.97, 0.22), 3.0, true)
		var sweep_start: float = fmod(anim_time * 2.8, TAU)
		draw_arc(c, 49.0, sweep_start, sweep_start + 1.45, 24, ring_col, 3.6, true)
	else:
		draw_arc(c, 49.0, 0.0, TAU, 48, ring_col, 4.2, true)

	# 6. Reflejo sutil de vidrio de zafiro en la mitad superior izquierda
	draw_arc(c, 44.0, PI * 1.12, PI * 1.62, 18, Color(1.0, 1.0, 1.0, 0.14), 5.0, true)
