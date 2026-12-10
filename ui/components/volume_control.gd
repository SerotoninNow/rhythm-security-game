class_name VolumeControl
extends PanelContainer
## a Windows 98 style volume slider for the Master bus. click the speaker to mute or unmute.
## the volume itself lives in GameState, which saves it between runs.

const SPEAKER := preload("res://ui/textures/speaker.png")
const SPEAKER_MUTED := preload("res://ui/textures/speaker_muted.png")

@onready var slider: HSlider = %Slider
@onready var speaker: TextureButton = %Speaker
@onready var percent: Label = %Percent

var _volume_before_mute := GameState.DEFAULT_VOLUME

func _ready() -> void:
	slider.value = GameState.volume
	_show(slider.value)
	slider.value_changed.connect(_on_slider_changed)
	speaker.pressed.connect(_toggle_mute)

func _on_slider_changed(value: float) -> void:
	GameState.volume = value
	GameState.save_volume()
	_show(value)

func _show(value: float) -> void:
	speaker.texture_normal = SPEAKER_MUTED if value <= 0.0 else SPEAKER
	percent.text = "%d%%" % roundi(value * 100.0)

func _toggle_mute() -> void:
	if slider.value > 0.0:
		_volume_before_mute = slider.value
		slider.value = 0.0
	else:
		slider.value = maxf(_volume_before_mute, slider.step)
