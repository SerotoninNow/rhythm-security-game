extends Control
## the title screen: a Windows 98 desktop with one full-size window holding the logo and the Start / Levels / Quit buttons.
## the window's title bar is the game's own frame (the game runs borderless): it minimizes, maximizes,
## drags and closes the real game window. its taskbar button minimizes the game too.
## Levels opens a dialog to pick a level. the volume control and the seed (type one, or Randomize) sit in the window's top-left corner.

@export var levels: Array[PackedScene] = [] ## the levels in order. Start plays the first one.

const PICKED_COLOR := Color(0, 0, 0.502) ## the chosen song's name.
const UNPICKED_COLOR := Color(0.35, 0.35, 0.35)

@onready var window: Win98Window = %Window
@onready var levels_window: Win98Window = %LevelsWindow
@onready var task_button: Button = %TaskButton
@onready var clock_label: Label = %ClockLabel

func _ready() -> void:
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
	%SeedEdit.text_submitted.connect(_on_seed_submitted)
	%SeedEdit.focus_exited.connect(func() -> void: _on_seed_submitted(%SeedEdit.text))
	%SeedEdit.text_changed.connect(_on_seed_typed)
	%RandomizeButton.pressed.connect(_on_randomize_pressed)
	_show_seed()
	%SongALabel.text = GameState.song_title(0)
	%SongBLabel.text = GameState.song_title(1)
	%SongToggle.button_pressed = GameState.song == 1
	%SongToggle.toggled.connect(_on_song_toggled)
	%SongALabel.gui_input.connect(_on_song_label_input.bind(false))
	%SongBLabel.gui_input.connect(_on_song_label_input.bind(true))
	_show_song()
	window.set_maximized.call_deferred(true) # the menu window fills the game window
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
		button.set_meta("name", button.text)
		if i < levels.size() and levels[i]:
			button.pressed.connect(_play.bind(levels[i]))
		else:
			button.disabled = true
			button.text += " (coming soon)"

func _open_levels() -> void:
	_show_seed()
	# each level's best score for the chosen song and speed
	%Prompt.text = "Choose a level (%s, %s):" % [GameState.song_title(), "Fast" if GameState.fast_mode else "Slow"]
	var buttons := %LevelList.get_children()
	for i in buttons.size():
		var button: Button = buttons[i]
		var best := GameState.high_score(i + 1)
		button.text = button.get_meta("name") + ("   Best: %d" % best if best > 0 else "")
	levels_window.show()
	levels_window.center()
	levels_window.move_to_front()
	var first_open: Button = %CancelButton
	for button: Button in %LevelList.get_children():
		if not button.disabled:
			first_open = button
			break
	first_open.grab_focus()

# --- song ---

func _on_song_toggled(second: bool) -> void:
	GameState.song = 1 if second else 0
	GameState.save_song()
	_show_song()

func _on_song_label_input(event: InputEvent, second: bool) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		%SongToggle.button_pressed = second

func _show_song() -> void:
	%SongALabel.add_theme_color_override("font_color", UNPICKED_COLOR if GameState.song == 1 else PICKED_COLOR)
	%SongBLabel.add_theme_color_override("font_color", PICKED_COLOR if GameState.song == 1 else UNPICKED_COLOR)

# --- seed ---

func _show_seed() -> void:
	%SeedEdit.text = str(GameState.player_seed)

## digits only.
func _on_seed_typed(text: String) -> void:
	var digits := ""
	for c in text:
		if c >= "0" and c <= "9":
			digits += c
	if digits != text:
		var caret: int = %SeedEdit.caret_column
		%SeedEdit.text = digits
		%SeedEdit.caret_column = mini(caret, digits.length())

func _on_seed_submitted(text: String) -> void:
	if text.is_valid_int():
		GameState.set_seed(text.to_int())
	_show_seed() # an empty box goes back to the current seed
	%SeedEdit.release_focus()

func _on_randomize_pressed() -> void:
	GameState.new_seed()
	_show_seed()

func _close_levels() -> void:
	levels_window.hide()
	if window.visible:
		%LevelsButton.grab_focus()

## like clicking the active program on a Windows taskbar: it minimizes. the button stays pressed.
func _on_task_button_toggled(on: bool) -> void:
	if not on:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
		task_button.set_pressed_no_signal(true)

func _quit() -> void:
	get_tree().quit()

## the taskbar clock, in 12-hour time like Windows 98.
func _update_clock() -> void:
	var now := Time.get_time_dict_from_system()
	var hour: int = now.hour % 12
	clock_label.text = "%d:%02d %s" % [12 if hour == 0 else hour, now.minute, "PM" if now.hour >= 12 else "AM"]
