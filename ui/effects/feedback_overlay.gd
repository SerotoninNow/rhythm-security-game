class_name FeedbackOverlay
extends Control
## full-screen feedback that never blocks clicks:
## show_good() pops a big green thumbs up in the middle, show_hurt() fades a red vignette in and out,
## show_count() pops a big number (for count-ins), show_judgment() floats a small "Perfect! +100" at a spot.

@onready var thumbs_up: TextureRect = %ThumbsUp
@onready var vignette: ColorRect = %Vignette
@onready var count_label: Label = %CountLabel

var _good_tween: Tween
var _hurt_tween: Tween
var _count_tween: Tween

func show_good() -> void:
	if _good_tween:
		_good_tween.kill()
	thumbs_up.pivot_offset = thumbs_up.size / 2.0
	thumbs_up.scale = Vector2(0.4, 0.4)
	thumbs_up.modulate.a = 1.0
	thumbs_up.show()
	_good_tween = create_tween()
	_good_tween.tween_property(thumbs_up, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_good_tween.tween_interval(0.45)
	_good_tween.tween_property(thumbs_up, "modulate:a", 0.0, 0.3)
	_good_tween.tween_callback(thumbs_up.hide)

func show_hurt() -> void:
	if _hurt_tween:
		_hurt_tween.kill()
	_hurt_tween = create_tween()
	_hurt_tween.tween_property(vignette.material, "shader_parameter/intensity", 1.0, 0.1)
	_hurt_tween.tween_property(vignette.material, "shader_parameter/intensity", 0.0, 0.6)

## pops up text in the middle, then fades it out over `duration` seconds.
func show_count(text: String, duration: float) -> void:
	if _count_tween:
		_count_tween.kill()
	count_label.text = text
	count_label.pivot_offset = count_label.size / 2.0
	count_label.scale = Vector2(1.5, 1.5)
	count_label.modulate.a = 1.0
	count_label.show()
	_count_tween = create_tween()
	_count_tween.tween_property(count_label, "scale", Vector2.ONE, duration * 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_count_tween.tween_property(count_label, "modulate:a", 0.0, duration * 0.6)
	_count_tween.tween_callback(count_label.hide)

## a small timing judgment ("Perfect! +100") that pops at `at` (global position), floats up and fades.
## several can show at once.
func show_judgment(text: String, color: Color, at: Vector2) -> void:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)
	label.reset_size()
	label.global_position = (at - label.size / 2.0).round()
	label.pivot_offset = label.size / 2.0
	label.scale = Vector2(1.4, 1.4)
	var tween := label.create_tween()
	tween.tween_property(label, "scale", Vector2.ONE, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "position:y", label.position.y - 14, 0.5)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.5).set_delay(0.2)
	tween.tween_callback(label.queue_free)
