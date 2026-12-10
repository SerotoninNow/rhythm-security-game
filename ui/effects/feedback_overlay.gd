class_name FeedbackOverlay
extends Control
## full-screen feedback that never blocks clicks:
## show_good() pops a big green thumbs up in the middle, show_hurt() fades a red vignette in and out,
## show_count() pops a big number (for count-ins).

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
