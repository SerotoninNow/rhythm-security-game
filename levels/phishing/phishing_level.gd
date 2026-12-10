extends Control
## level 1: phishing. a Windows 98 mail client. the music plays, and a new email lands at the top of
## the inbox every few beats. open an email from the list, and use the > arrow to jump to the newest
## unread one. some emails have a link: clicking a safe one shows a thumbs up, clicking a dangerous one
## hurts (red flash, screen shake, one block of health). letting too much mail pile up unread hurts too.
## the emails come from the player's seed, so every replay has the same links in the same places.
## the level is won when the song reaches level_beats (or ends), and lost when health runs out.

const HOME_SCENE := "res://scenes/menus/home_screen.tscn"
const LEVEL_KEY := "phishing"

@export var templates: JSON = preload("res://levels/phishing/emails.json")
@export_group("Timing")
@export var level_beats := 432 ## how long the level lasts: the whole song, 432 beats at 136 BPM (3:10).
@export var first_email_beat := 8 ## the first email arrives after two bars.
@export var beats_per_email := 8 ## a new email every 8 beats (2 bars, about 3.5 seconds at 136 BPM).
@export_group("Difficulty")
@export_range(0.0, 1.0) var link_chance := 0.6 ## how often an email has a link.
@export_range(0.0, 1.0) var danger_chance := 0.5 ## how often a link is dangerous.
@export var unread_limit := 6 ## more unread emails than this costs health when the next one arrives. 0 turns it off.
@export_group("Effects")
@export var shake_on_hurt := true
@export var shake_strength := 6.0

const READ_COLOR := Color(0.35, 0.35, 0.35)
const UNREAD_COLOR := Color(0, 0, 0)
const HOVER_COLOR := Color(1, 1, 1)
const BEAT_LIGHT_ON := Color(0, 0.8, 0)
const BEAT_LIGHT_OFF := Color(0, 0.25, 0)

@onready var stage: Control = %Stage
@onready var conductor: Conductor = %Conductor
@onready var mail_window: Win98Window = %MailWindow
@onready var life_bar: LifeBar = %LifeBar
@onready var feedback: FeedbackOverlay = %FeedbackOverlay
@onready var link_button: LinkButton = %LinkButton

var emails: Array[Dictionary] = [] ## every email in the level, in the order they arrive.
var arrived := 0 ## how many of them are in the inbox so far.
var current := -1 ## the open email, or -1 in the inbox.
var safe_links_opened := 0
var dangerous_links_clicked := 0
var _rows: Array[Button] = []
var _finished := false
var _shake_tween: Tween
var _light_tween: Tween

func _ready() -> void:
	var email_count := maxi(0, ceili(float(level_beats - first_email_beat) / beats_per_email))
	var rng := GameState.rng_for(LEVEL_KEY)
	emails = EmailGenerator.generate(templates.data.templates, email_count, rng, link_chance, danger_chance)
	_add_times(rng)

	mail_window.set_maximized.call_deferred(true)
	mail_window.close_requested.connect(_go_home)
	%BackButton.pressed.connect(show_inbox)
	%NextButton.pressed.connect(_open_newest_unread)
	link_button.pressed.connect(_on_link_pressed)
	life_bar.emptied.connect(_on_life_emptied)
	%RetryButton.pressed.connect(get_tree().reload_current_scene)
	%HomeButton.pressed.connect(_go_home)
	%ResultWindow.close_requested.connect(_go_home)
	conductor.beat.connect(_on_beat)
	conductor.finished.connect(_on_song_finished)
	show_inbox()
	_set_status("Waiting for new mail...")
	conductor.start()

func _process(_delta: float) -> void:
	var seconds_left := maxf(0.0, conductor.time_until_beat(level_beats))
	%TimeLeft.text = "%d:%02d left" % [int(seconds_left) / 60, int(seconds_left) % 60]

# --- the beat ---

func _on_beat(number: int) -> void:
	if _finished:
		return
	_flash_beat_light(number % 4 == 0)
	if number >= level_beats:
		_finish(true)
	elif number >= first_email_beat and (number - first_email_beat) % beats_per_email == 0 and arrived < emails.size():
		_deliver_next_email()

## in case the song is shorter than level_beats.
func _on_song_finished() -> void:
	if not _finished:
		_finish(true)

func _flash_beat_light(downbeat: bool) -> void:
	if _light_tween:
		_light_tween.kill()
	%BeatLight.color = BEAT_LIGHT_ON if downbeat else BEAT_LIGHT_ON.darkened(0.3)
	_light_tween = create_tween()
	_light_tween.tween_property(%BeatLight, "color", BEAT_LIGHT_OFF, conductor.seconds_per_beat() * 0.6)

func _deliver_next_email() -> void:
	var i := arrived
	arrived += 1
	_add_row(i)
	%NewMailSound.play()
	_set_status("New message from %s" % emails[i].sender)
	if unread_limit > 0 and _unread_count() > unread_limit:
		_set_status("Inbox full! Read your mail to keep up.")
		_hurt()
	_update_counter()
	%NextButton.disabled = _unread_count() == 0

# --- inbox ---

func show_inbox() -> void:
	current = -1
	%InboxView.show()
	%EmailView.hide()
	%BackButton.hide()
	%ToolbarTitle.show()
	%NextButton.disabled = _unread_count() == 0
	_update_counter()

func _unread_count() -> int:
	var count := 0
	for i in arrived:
		if not emails[i].read:
			count += 1
	return count

func _update_counter() -> void:
	var unread := _unread_count()
	if current < 0:
		%Counter.text = "%d messages, %d unread" % [arrived, unread]
	else:
		%Counter.text = "%d unread" % unread

## each email arrives a few minutes after the last, starting in the morning.
func _add_times(rng: RandomNumberGenerator) -> void:
	var minutes := 9 * 60 + rng.randi_range(0, 20)
	for email in emails:
		var hour := (minutes / 60) % 12
		email.time = "%d:%02d %s" % [12 if hour == 0 else hour, minutes % 60, "PM" if minutes >= 12 * 60 else "AM"]
		minutes += rng.randi_range(1, 6)

## new rows go on top, like a real inbox.
func _add_row(i: int) -> void:
	var email := emails[i]
	var row := Button.new()
	row.theme_type_variation = &"ListRow"
	row.custom_minimum_size.y = 18
	row.focus_mode = Control.FOCUS_NONE
	var columns := HBoxContainer.new()
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_theme_constant_override("separation", 12)
	row.add_child(columns)
	columns.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	columns.offset_left = 4
	columns.offset_right = -4
	var preview := " ".join((email.body as String).replace("\n", " ").split(" ", false))
	columns.add_child(_row_label(email.sender, 150, false))
	columns.add_child(_row_label("%s - %s" % [email.subject, preview], 0, true))
	columns.add_child(_row_label(email.time, 64, false))
	row.pressed.connect(open_email.bind(i))
	row.mouse_entered.connect(_color_row.bind(i, true))
	row.mouse_exited.connect(_color_row.bind(i, false))
	%Rows.add_child(row)
	%Rows.move_child(row, 0)
	_rows.append(row)
	_color_row(i, false)

func _row_label(text: String, width: int, expand: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = width
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if expand:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label

func _color_row(i: int, hovered: bool) -> void:
	var color := HOVER_COLOR if hovered else (READ_COLOR if emails[i].read else UNREAD_COLOR)
	for label in _rows[i].get_child(0).get_children():
		label.add_theme_color_override("font_color", color)

# --- one email ---

func open_email(i: int) -> void:
	if _finished:
		return
	current = i
	var email := emails[i]
	email.read = true
	_color_row(i, false)
	%Subject.text = email.subject
	%From.text = "%s <%s>" % [email.sender, email.address]
	%Time.text = email.time
	%Body.text = email.body
	%LinkBox.visible = email.kind != EmailGenerator.LinkKind.NONE
	%LinkPrompt.text = email.link_prompt
	link_button.text = email.link
	link_button.disabled = email.clicked
	%InboxView.hide()
	%EmailView.show()
	%ToolbarTitle.hide()
	%BackButton.show()
	%NextButton.disabled = _unread_count() == 0
	_update_counter()

## the > arrow: the newest email that hasn't been read yet.
func _open_newest_unread() -> void:
	for i in range(arrived - 1, -1, -1):
		if not emails[i].read:
			open_email(i)
			return

func _on_link_pressed() -> void:
	var email := emails[current]
	if email.clicked or _finished:
		return
	email.clicked = true
	link_button.disabled = true
	if email.kind == EmailGenerator.LinkKind.SAFE:
		safe_links_opened += 1
		feedback.show_good()
	else:
		dangerous_links_clicked += 1
		_set_status("That link was a trap!")
		_hurt()

func _hurt() -> void:
	feedback.show_hurt()
	_shake()
	life_bar.damage()

func _shake() -> void:
	if not shake_on_hurt:
		return
	if _shake_tween:
		_shake_tween.kill()
	_shake_tween = create_tween()
	for i in 6:
		var offset := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake_strength * (1.0 - i / 6.0)
		_shake_tween.tween_property(stage, "position", offset.round(), 0.04)
	_shake_tween.tween_property(stage, "position", Vector2.ZERO, 0.04)

func _set_status(text: String) -> void:
	%StatusText.text = text

# --- the end ---

func _on_life_emptied() -> void:
	_finished = true
	conductor.stop()
	await get_tree().create_timer(0.7).timeout
	_finish(false)

func _finish(won: bool) -> void:
	_finished = true
	conductor.stop()
	if won:
		%ResultTitle.text = "You survived the inbox!"
		%ResultMessage.text = "Safe links opened: %d\nDangerous links clicked: %d" % [safe_links_opened, dangerous_links_clicked]
	else:
		%ResultTitle.text = "Computer compromised!"
		%ResultMessage.text = "Too many dangerous links, or too much unread mail.\nCheck the spelling, the numbers and the https://\nbefore you click."
	%Blocker.show()
	%ResultWindow.show()
	%ResultWindow.center()
	%RetryButton.grab_focus()

func _go_home() -> void:
	get_tree().change_scene_to_file(HOME_SCENE)
