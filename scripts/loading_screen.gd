class_name LoadingScreen
extends CanvasLayer
## What you see while the world is being built (main.gd builds it in steps, drawing a frame of
## this between them): the name, what's being made right now, a bar, and a tip.

const BG := Color("12151b")
const INK := Color("f2efe6")
const DIM := Color("8c919b")
const ACCENT := Color("e0a43a")

const TIPS := [
	"Esc pauses and opens the map. On foot you can fast travel to anywhere you've a name for.",
	"Settings → Show FPS counter puts the frame rate under the minimap.",
	"On integrated graphics, Settings → Optimise for integrated graphics is the quick fix.",
	"Linnéa, the 747, waits on her stand at Småland Airport. I starts her up.",
	"Australia is about eight minutes of cruise away. Bring the rally car.",
	"The shop in Ekeby sells rifles, rods and cartridges. Skjutbanan is next door.",
	"V switches between the cockpit and the chase view in anything you drive or fly.",
	"The road trains wait south of Alice Springs, on the Stuart Highway.",
	"Tab opens the map straight away.",
]

var _step: Label
var _bar: ColorRect
var _bar_bg: ColorRect
var _tip: Label
var _frac := 0.0
var _shown := 0.0
var _tip_i := 0
var _tip_t := 0.0
var _fade := -1.0
var _root: Control

func _init() -> void:
	layer = 128

func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(560, 0)
	box.position = Vector2(-280, -90)
	box.add_theme_constant_override("separation", 14)
	_root.add_child(box)
	var title := _label("Midtown on Foot", 46, INK)
	box.add_child(title)
	_step = _label("", 18, DIM)
	box.add_child(_step)
	_bar_bg = ColorRect.new()
	_bar_bg.color = Color("262a33")
	_bar_bg.custom_minimum_size = Vector2(560, 6)
	box.add_child(_bar_bg)
	_bar = ColorRect.new()
	_bar.color = ACCENT
	_bar.size = Vector2(0, 6)
	_bar_bg.add_child(_bar)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 24)
	box.add_child(gap)
	_tip = _label("", 15, DIM)
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.custom_minimum_size = Vector2(560, 0)
	box.add_child(_tip)
	_tip_i = int(Time.get_unix_time_from_system()) % TIPS.size()
	_tip.text = TIPS[_tip_i]

func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

## What's being built now, and how far along the whole build is (0..1).
func step(text: String, frac: float) -> void:
	_step.text = text + "…"
	_frac = frac
	_shown = maxf(_shown, frac)   # (the build blocks between steps, so there's no easing to see)
	_bar.size = Vector2(_bar_bg.size.x * _shown, 6)

## Done: fade away and go.
func finish() -> void:
	_step.text = "Ready."
	_bar.size = Vector2(_bar_bg.size.x, 6)
	_fade = 0.0

func _process(dt: float) -> void:
	_tip_t += dt
	if _tip_t > 6.0:
		_tip_t = 0.0
		_tip_i = (_tip_i + 1) % TIPS.size()
		_tip.text = TIPS[_tip_i]
	if _fade >= 0.0:
		_fade += dt
		_root.modulate.a = 1.0 - clampf(_fade / 0.5, 0.0, 1.0)
		if _fade > 0.5: queue_free()
