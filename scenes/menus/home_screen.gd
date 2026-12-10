extends Control
## the title screen: a Windows 98 desktop with one window holding the logo and the Start / Levels / Quit buttons.
## minimizing the window sends it to the taskbar; clicking its taskbar button brings it back.
## Levels opens a dialog to pick a level. the volume control sits in the top-left corner.

@export var levels: Array[PackedScene] = [] ## the levels in order. Start plays the first one.

@onready var window: Win98Window = %Window
@onready var levels_window: Win98Window = %LevelsWindow
@onready var task_button: Button = %TaskButton
@onready var clock_label: Label = %ClockLabel

func _ready() -> void:
	window.minimize_requested.connect(_minimize)
	window.close_requested.connect(_quit)
	%StartButton.pressed.connect(_on_start_pressed)
	%LevelsButton.pressed.connect(_open_levels)
	%QuitButton.pressed.connect(_quit)
	levels_window.close_requested.connect(_close_levels)
	%CancelButton.pressed.connect(_close_levels)
	_set_up_level_buttons()
	task_button.toggled.connect(_on_task_button_toggled)
	%ClockTimer.timeout.connect(_update_clock)
	_update_clock()
	window.center.call_deferred()
	%StartButton.grab_focus.call_deferred()

func _unhandled_input(event: InputEvent) -> void:
	if levels_window.visible and event.is_action_pressed("ui_cancel"):
		_close_levels()
		get_viewport().set_input_as_handled()

func _on_start_pressed() -> void:
	if levels.is_empty() or levels[0] == null:
		print("Start pressed: no levels set on HomeScreen yet.")
		return
	_play(levels[0])

func _play(level: PackedScene) -> void:
	get_tree().change_scene_to_packed(level)

## one button per level, in order. a level with no scene yet is greyed out.
func _set_up_level_buttons() -> void:
	var buttons := %LevelList.get_children()
	for i in buttons.size():
		var button: Button = buttons[i]
		if i < levels.size() and levels[i]:
			button.pressed.connect(_play.bind(levels[i]))
		else:
			button.disabled = true
			button.text += " (coming soon)"

func _open_levels() -> void:
	%SeedLabel.text = "Seed: %d" % GameState.player_seed
	levels_window.show()
	levels_window.center()
	levels_window.move_to_front()
	var first_open: Button = %CancelButton
	for button: Button in %LevelList.get_children():
		if not button.disabled:
			first_open = button
			break
	first_open.grab_focus()

func _close_levels() -> void:
	levels_window.hide()
	if window.visible:
		%LevelsButton.grab_focus()

func _minimize() -> void:
	task_button.button_pressed = false

func _on_task_button_toggled(on: bool) -> void:
	window.visible = on
	if on:
		%StartButton.grab_focus()

func _quit() -> void:
	get_tree().quit()

## the taskbar clock, in 12-hour time like Windows 98.
func _update_clock() -> void:
	var now := Time.get_time_dict_from_system()
	var hour: int = now.hour % 12
	clock_label.text = "%d:%02d %s" % [12 if hour == 0 else hour, now.minute, "PM" if now.hour >= 12 else "AM"]
