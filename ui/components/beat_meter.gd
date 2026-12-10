class_name BeatMeter
extends Control
## shows the player when to read and when to click, Windows 98 progress-bar style:
## a READ bar that fills beat by beat, then a CLICK! box that turns green and flashes on the click beat.
## set the window with set_window(), then feed it the song position (in beats) every frame with set_position_beats().

const READ_FILL := Color(0.55, 0.65, 0.95)
const READ_TEXT := Color(0, 0, 0.502)
const TICK := Color(0.75, 0.75, 0.75)
const CLICK_IDLE := Color(0.85, 0.85, 0.85)
const CLICK_ACTIVE := Color(0, 0.62, 0)
const CLICK_FLASH := Color(0.3, 0.95, 0.3)
const CLICK_DONE := Color(0.75, 0.75, 0.75)

@export var click_box_width := 84.0
@export var gap := 4.0

var start_beat := 0 ## when this email's cycle began (it arrived).
var click_beat := 3 ## the beat to click on.
var end_beat := 4 ## when the next email replaces this one.
var done := false: ## the player already chose.
	set(value):
		done = value
		queue_redraw()

var _position := 0.0 ## the song position, in beats.

func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(300, 22)

func set_window(start: int, click: int, end: int) -> void:
	start_beat = start
	click_beat = click
	end_beat = end
	queue_redraw()

func set_position_beats(beats: float) -> void:
	_position = beats
	queue_redraw()

## "read", "click" or "done", for whoever needs to know.
func phase() -> String:
	if done:
		return "done"
	return "click" if _position >= click_beat else "read"

func _draw() -> void:
	var frame := get_theme_stylebox("panel", "ListPanel")
	var font := get_theme_default_font()
	var font_size := get_theme_default_font_size()
	var read_rect := Rect2(0, 0, size.x - click_box_width - gap, size.y)
	var click_rect := Rect2(size.x - click_box_width, 0, click_box_width, size.y)

	# READ: fills smoothly from the start beat to the click beat, with a tick per beat
	frame.draw(get_canvas_item(), read_rect)
	var inner := read_rect.grow(-2)
	var read_beats := maxi(click_beat - start_beat, 1)
	var filled := clampf((_position - start_beat) / read_beats, 0.0, 1.0)
	if done:
		filled = 1.0
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * filled, inner.size.y)), READ_FILL if not done else CLICK_DONE)
	for b in range(1, read_beats):
		var x := inner.position.x + inner.size.x * b / read_beats
		draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), TICK)
	_draw_centered(font, font_size, "READ", inner, READ_TEXT)

	# CLICK!: grey until the click beat, then green, flashing brightest right on the beat
	frame.draw(get_canvas_item(), click_rect)
	var click_inner := click_rect.grow(-2)
	var color := CLICK_IDLE
	var text := "CLICK"
	var text_color := Color(0.5, 0.5, 0.5)
	if done:
		color = CLICK_DONE
		text = "DONE"
		text_color = Color(0.3, 0.3, 0.3)
	elif _position >= click_beat:
		var into_beat := fposmod(_position - click_beat, 1.0)
		color = CLICK_FLASH.lerp(CLICK_ACTIVE, clampf(into_beat * 2.0, 0.0, 1.0))
		text = "CLICK!"
		text_color = Color.WHITE
	draw_rect(click_inner, color)
	_draw_centered(font, font_size, text, click_inner, text_color)

func _draw_centered(font: Font, font_size: int, text: String, rect: Rect2, color: Color) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := rect.position.y + (rect.size.y + font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	draw_string(font, Vector2(rect.get_center().x - text_size.x / 2.0, baseline).round(), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
