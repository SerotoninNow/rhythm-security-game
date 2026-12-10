extends Control
## the phishing levels: a Windows 98 mail client, played to the song.
## levels 1-3 each play one part of the song (song_map.json "parts"); level 4 (part = -1) plays all of it.
## every level deals its emails from the same full-song list, so a part has the same links as that stretch
## of the full song.
## new emails land on the beat; how often depends on the song section (see song_map.json):
## one per bar in the drops, fewer in the calm parts, none in the breaks.
##
## every email has a link. the player either clicks it (good if safe, hurts if dangerous) or
## deletes the email with the button under the link or the Delete key (good if it was phishing,
## hurts if it was safe).
## each email gets a beat-locked cycle: it slides in on a beat, 2 beats to read, 1 to click, and the next one
## replaces it on its beat, clicked or not (an email left alone counts as missed). the "waiting for new mail"
## screen only shows if the player clicks early and the next email is still more than a beat away.
## in the inbox list view mail piles up instead, and more than unread_limit unread emails hurts.
## the emails come from the player's seed, so every replay has the same links in the same places.
##
## sections marked "popup" in the song map send pop-up ads instead (see PopupLayer): close each one with
## the X in its own title bar before its click beat. clicking anything inside it hurts; too many open hurts.

const HOME_SCENE := "res://scenes/menus/home_screen.tscn"
const LEVEL_KEY := "phishing"
const LEVEL_PATH := "res://levels/phishing/level_%d.tscn" ## levels 1-3 are parts 0-2, level 4 is the whole song.

@export var templates: JSON = preload("res://levels/phishing/emails.json")
@export var song_map: JSON = preload("res://levels/phishing/song_map.json")
@export var popup_data: JSON = preload("res://levels/popups/popups.json")
@export var part := 0 ## which part of the song to play (0, 1, 2 from song_map.json), or -1 for the whole song (level 4).
@export_group("Difficulty")
@export_range(0.0, 1.0) var link_chance := 1.0 ## how often an email has a link.
@export_range(0.0, 1.0) var danger_chance := 0.5 ## how often a link is dangerous.
@export var unread_limit := 6 ## more unread emails than this costs health when the next one arrives. 0 turns it off.
@export var heal_streak := 2 ## this many correct choices in a row gives back 1 health. 0 turns it off.
@export var popup_limit := 3 ## more open pop-ups than this costs health when the next one lands. 0 turns it off.
@export_group("Effects")
@export var shake_on_hurt := true
@export var shake_strength := 6.0
@export var link_pulse := 0.06 ## how much the link grows on each beat. 0 turns it off.
@export var click_cue_sound := true ## a soft tick on each email's click beat.

const EMAIL_HELP := """Mail arrives on the beat. Read the link while the READ bar fills, choose on CLICK!
Safe link? Click it. Phishing? Delete it. Wrong costs health; 2 right in a row heals 1.

A link is phishing if it has any of these:
-  http:// instead of https://   (http://megabank.com)
-  a number in place of a letter: 0 1 3 4 5 8 for o l/i e a s b   (megab4nk.com)
-  a misspelled name: letters swapped, doubled or missing   (megbank.com)
-  the real name, then someone else's address   (megabank.com.account-verify.com)
-  the wrong ending   (megabank.co instead of megabank.com)"""

const POPUP_HELP := """Pop-ups land on the beat. Close each one before its CLICK! beat,
using the X in its own title bar (the blue bar at the top).

Everything inside a pop-up is part of the ad, so don't click:
-  the picture or its text
-  its button, even one that says "Close" or "No thanks"
-  an X on the picture: it looks real, but it isn't in the title bar
Pop-ups you leave open pile up, and too many at once costs health.
Close 2 in a row the safe way to get 1 health back."""

const POPUP_SHORT := """Pop-ups: close them with the X in their title bar. Anything inside one is part of the ad."""

const READ_COLOR := Color(0.35, 0.35, 0.35)
const UNREAD_COLOR := Color(0, 0, 0)
const HOVER_COLOR := Color(1, 1, 1)
const SPEED_ON_COLOR := Color(0, 0, 0.502)
const BEAT_LIGHT_ON := Color(0, 0.8, 0)
const BEAT_LIGHT_OFF := Color(0, 0.25, 0)

@onready var stage: Control = %Stage
@onready var conductor: Conductor = %Conductor
@onready var mail_window: Win98Window = %MailWindow
@onready var life_bar: LifeBar = %LifeBar
@onready var feedback: FeedbackOverlay = %FeedbackOverlay
@onready var link_button: LinkButton = %LinkButton
@onready var beat_meter: BeatMeter = %BeatMeter
@onready var popup_layer: PopupLayer = %PopupLayer

var emails: Array[Dictionary] = [] ## every email in the level, in the order they arrive.
var arrived := 0 ## how many of them are in the inbox so far.
var current := -1 ## the open email. -1 is the inbox; arrived (one past the last) is "waiting for new mail".
var level_beats := 0 ## the level ends on this beat.
var start_beat := 0 ## the level's first beat. parts after the first start the music a bar earlier, for the count-in.
var part_name := "Finale" ## shown after the level number, like the Levels menu.
var popups: Array[Dictionary] = [] ## every pop-up in the level, in the order they land.
var stats := {"safe_opened": 0, "phish_deleted": 0, "phish_clicked": 0, "safe_deleted": 0, "missed": 0,
		"popups_closed": 0, "ads_clicked": 0, "popups_missed": 0}

var _arrival_beats := {} ## beat number -> true, for each beat a new email lands on.
var _arrival_list: Array[int] = [] ## the same beats, in order: email i lands on _arrival_list[i].
var _section_starts := {} ## beat number -> section, for status messages.
var _popup_list: Array[int] = [] ## the beats pop-ups land on: pop-up i lands on _popup_list[i].
var _popups_shown := 0
var _streak := 0 ## correct choices in a row. a mistake or a miss starts it over.
var _rows: Array[Button] = []
var _finished := false
var _shake_tween: Tween
var _light_tween: Tween
var _pulse_tween: Tween
var _sliding := false
var _queued_slide := -1 ## an email that arrived mid-slide, to slide to as soon as the slide ends.
var _started := false

func _ready() -> void:
	_build_schedule()

	mail_window.set_maximized.call_deferred(true)
	mail_window.title = "Level %d - Inbox - Mail" % level_number()
	mail_window.close_requested.connect(get_tree().quit) # it's the game's window frame, so close quits
	%BackButton.pressed.connect(show_inbox)
	%DeleteButton.pressed.connect(_delete_current)
	%StartButton.pressed.connect(_start)
	%SpeedToggle.button_pressed = GameState.fast_mode
	%SpeedToggle.toggled.connect(_on_speed_toggled)
	%SlowLabel.gui_input.connect(_on_speed_label_input.bind(false))
	%FastLabel.gui_input.connect(_on_speed_label_input.bind(true))
	_show_speed()
	link_button.pressed.connect(_on_link_pressed)
	life_bar.emptied.connect(_on_life_emptied)
	%RetryButton.pressed.connect(get_tree().reload_current_scene)
	%HomeButton.pressed.connect(_go_home)
	%NextButton.pressed.connect(_next_level)
	%ResultWindow.close_requested.connect(_go_home)
	popup_layer.closed_safely.connect(_on_popup_closed)
	popup_layer.ad_clicked.connect(_on_ad_clicked)
	popup_layer.missed.connect(_on_popup_missed)
	conductor.beat.connect(_on_beat)
	conductor.finished.connect(_on_song_finished)
	open_email(0) # nothing has arrived yet, so this shows the instructions and the Start button
	_set_status("%s. Press Start when you're ready." % level_title())
	%StartButton.grab_focus()

## counts in 1, 2, 3 on the song's tempo, then the level's first beat lands where "4" would be.
## the first part counts in over silence; later parts start the music a bar early and count in over it.
func _start() -> void:
	if _started:
		return
	_started = true
	%StartButton.hide()
	%SpeedBox.hide()
	if emails.is_empty():
		open_email(0) # a pop-up-only level swaps How to play for a short reminder
	_set_status("Get ready...")
	var beat := conductor.seconds_per_beat()
	if start_beat >= 4:
		conductor.start((start_beat - 4) * beat + conductor.first_beat_offset) # counted in by _on_beat
		return
	for n in 3:
		get_tree().create_timer(n * beat).timeout.connect(_count.bind(n + 1))
	var song_start := 3 * beat - conductor.first_beat_offset
	if song_start > 0.0:
		get_tree().create_timer(song_start).timeout.connect(conductor.start)
	else:
		conductor.start()

func _count(number: int) -> void:
	feedback.show_count(str(number), conductor.seconds_per_beat())
	%CountSound.play()

## works out when each email lands (from the song map and the Slow/Fast choice) and makes the emails.
func _build_schedule() -> void:
	_arrival_beats.clear()
	_arrival_list.clear()
	_popup_list.clear()
	_section_starts.clear()
	_read_song_map()
	popups = PopupLayer.generate(popup_data.data, _popup_list.size(), GameState.rng_for(LEVEL_KEY + ":popups"))
	var kept_popups: Array[Dictionary] = []
	var popup_beats: Array[int] = []
	for i in _popup_list.size():
		if _popup_list[i] >= start_beat and _popup_list[i] < level_beats:
			kept_popups.append(popups[i])
			popup_beats.append(_popup_list[i])
	popups = kept_popups
	_popup_list = popup_beats
	var rng := GameState.rng_for(LEVEL_KEY)
	emails = EmailGenerator.generate(templates.data.templates, _arrival_list.size(), rng, link_chance, danger_chance)
	_add_times(rng)
	# keep only this part's emails
	var kept: Array[Dictionary] = []
	var beats: Array[int] = []
	for i in _arrival_list.size():
		if _arrival_list[i] >= start_beat and _arrival_list[i] < level_beats:
			kept.append(emails[i])
			beats.append(_arrival_list[i])
	emails = kept
	_arrival_list = beats
	_arrival_beats.clear()
	for b in beats:
		_arrival_beats[b] = true

# --- Slow / Fast ---

func _on_speed_toggled(fast: bool) -> void:
	if _started:
		return
	GameState.fast_mode = fast
	GameState.save_fast_mode()
	_build_schedule()
	_show_speed()

## clicking the words "Slow" or "Fast" flips the switch too.
func _on_speed_label_input(event: InputEvent, fast: bool) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		%SpeedToggle.button_pressed = fast

func _show_speed() -> void:
	var fast := GameState.fast_mode
	%SlowLabel.add_theme_color_override("font_color", READ_COLOR if fast else SPEED_ON_COLOR)
	%FastLabel.add_theme_color_override("font_color", SPEED_ON_COLOR if fast else READ_COLOR)
	%SpeedHint.text = ("Fast: twice as much. In the drops, 1 beat to read and 1 to click." if fast
			else "Slow: in the drops, one per bar with time to read it.")

## turns the song map's sections into the beats that emails arrive on.
## Fast halves the gap between emails (never below 2 beats: 1 to read, 1 to click).
func _read_song_map() -> void:
	var map: Dictionary = song_map.data
	conductor.bpm = map.bpm
	conductor.first_beat_offset = map.first_beat_offset
	var song_beats := int(map.length_bars) * 4
	start_beat = 0
	level_beats = song_beats
	part_name = "Finale"
	if part >= 0 and part < map.parts.size():
		var p: Dictionary = map.parts[part]
		start_beat = (int(p.start_bar) - 1) * 4
		level_beats = int(p.end_bar) * 4
		part_name = p.name
	var sections: Array = map.sections
	for s in sections.size():
		var section: Dictionary = sections[s]
		var start := (int(section.start_bar) - 1) * 4
		var end := (int(sections[s + 1].start_bar) - 1) * 4 if s + 1 < sections.size() else song_beats
		_section_starts[start] = section
		var every := int(section.get("beats_per_email", 0))
		if GameState.fast_mode and every > 0:
			every = maxi(2, every / 2)
		if every <= 0:
			continue
		match section.get("activity", "email"):
			"email":
				for beat in range(start, end, every):
					_arrival_beats[beat] = true
					_arrival_list.append(beat)
			"popup":
				for beat in range(start, end, every):
					_popup_list.append(beat)

func _process(_delta: float) -> void:
	var beats := conductor.song_time / conductor.seconds_per_beat()
	if beat_meter.is_visible_in_tree():
		beat_meter.set_position_beats(beats)
	popup_layer.set_position_beats(beats)
	if _finished: # keep the last time shown
		return
	var level_length := (level_beats - start_beat) * conductor.seconds_per_beat()
	var seconds_left := clampf(conductor.time_until_beat(level_beats), 0.0, level_length) # the count-in doesn't add time
	if not conductor.playing:
		seconds_left = level_length
	%TimeLeft.text = "%d:%02d left" % [int(seconds_left) / 60, int(seconds_left) % 60]

func _unhandled_input(event: InputEvent) -> void:
	if _finished or not %EmailClip.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		_delete_current()
		get_viewport().set_input_as_handled()

# --- the beat ---

func _on_beat(number: int) -> void:
	if _finished:
		return
	_flash_beat_light(number % 4 == 0)
	_pulse_link(number % 4 == 0)
	if number < start_beat: # the lead-in bar before a later part: count 1, 2, 3
		if number >= start_beat - 3:
			_count(number - start_beat + 4)
			_set_status("Get ready...")
		return
	if number >= level_beats:
		_finish(true)
		return
	if _section_starts.has(number) and _section_starts[number].has("status"):
		_set_status(_section_starts[number].status)
	var popup_cue := popup_layer.on_beat(number)
	if _popups_shown < popups.size() and _popup_list[_popups_shown] == number:
		_show_next_popup()
	elif _arrival_beats.has(number) and arrived < emails.size():
		_deliver_next_email()
	elif click_cue_sound and (popup_cue or (number == beat_meter.click_beat and beat_meter.is_visible_in_tree() and not beat_meter.done)):
		%CueSound.play()

## in case the song is shorter than the map says.
func _on_song_finished() -> void:
	if not _finished:
		_finish(true)

func _flash_beat_light(downbeat: bool) -> void:
	if _light_tween:
		_light_tween.kill()
	%BeatLight.color = BEAT_LIGHT_ON if downbeat else BEAT_LIGHT_ON.darkened(0.3)
	_light_tween = create_tween()
	_light_tween.tween_property(%BeatLight, "color", BEAT_LIGHT_OFF, conductor.seconds_per_beat() * 0.6)

func _pulse_link(downbeat: bool) -> void:
	if link_pulse <= 0.0 or not link_button.is_visible_in_tree():
		return
	if _pulse_tween:
		_pulse_tween.kill()
	link_button.pivot_offset = link_button.size / 2.0
	link_button.scale = Vector2.ONE * (1.0 + link_pulse * (1.0 if downbeat else 0.5))
	_pulse_tween = create_tween()
	_pulse_tween.tween_property(link_button, "scale", Vector2.ONE, conductor.seconds_per_beat() * 0.5).set_ease(Tween.EASE_OUT)

func _deliver_next_email() -> void:
	var i := arrived
	arrived += 1
	_add_row(i)
	%NewMailSound.play()
	if %EmailClip.visible: # reading: the new email replaces whatever is open, on the beat
		if current >= 0 and current < i and not emails[current].decided:
			stats.missed += 1
			_streak = 0
			_set_status("Too slow! That one got away.")
		_slide_to(i)
	else:
		_set_status("New message from %s" % emails[i].sender)
	if unread_limit > 0 and _unread_count() > unread_limit:
		_set_status("Inbox full! Read your mail to keep up.")
		_hurt()
	_update_buttons()

# --- pop-ups ---

func _show_next_popup() -> void:
	var i := _popups_shown
	_popups_shown += 1
	var arrive := _popup_list[i]
	var deadline := _popup_list[i + 1] if i + 1 < _popup_list.size() else mini(arrive + 4, level_beats)
	popup_layer.spawn(popups[i], arrive, deadline)
	%PopupSound.play()
	if popup_limit > 0 and popup_layer.open_count() > popup_limit:
		_set_status("Too many pop-ups! Close them faster.")
		_hurt()

func _on_popup_closed() -> void:
	stats.popups_closed += 1
	feedback.show_good()
	_set_status("Closed it the safe way!")
	_count_good()

func _on_ad_clicked(what: String) -> void:
	stats.ads_clicked += 1
	match what:
		"fake_x": _set_status("That X was fake! Use the X in the title bar.")
		"button": _set_status("That button was part of the ad!")
		_: _set_status("You clicked the ad!")
	_hurt()

func _on_popup_missed() -> void:
	stats.popups_missed += 1
	_streak = 0

# --- inbox ---

func show_inbox() -> void:
	current = -1
	%InboxView.show()
	%EmailClip.hide()
	%BackButton.hide()
	%ToolbarTitle.show()
	_update_buttons()

func _unread_count() -> int:
	var count := 0
	for i in arrived:
		if not emails[i].read and not emails[i].deleted:
			count += 1
	return count

func _in_inbox_count() -> int:
	return range(arrived).filter(func(i): return not emails[i].deleted).size()

## each email arrives a few minutes after the last, starting in the morning.
func _add_times(rng: RandomNumberGenerator) -> void:
	var minutes := 9 * 60 + rng.randi_range(0, 20)
	for email in emails:
		var hour := (minutes / 60) % 12
		email.time = "%d:%02d %s" % [12 if hour == 0 else hour, minutes % 60, "PM" if minutes >= 12 * 60 else "AM"]
		email.deleted = false
		email.decided = false
		minutes += rng.randi_range(1, 4)

## new rows go on top, like a real inbox, and flash once.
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
	row.modulate = Color(0.4, 0.6, 1.0)
	row.create_tween().tween_property(row, "modulate", Color.WHITE, conductor.seconds_per_beat())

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

# --- reading ---

## opens email i. i == arrived means "the next one hasn't come yet": show a waiting screen,
## and the email opens by itself when it lands.
func open_email(i: int) -> void:
	if _finished:
		return
	current = i
	%InboxView.hide()
	%EmailClip.show()
	%ToolbarTitle.hide()
	%BackButton.show()
	if i >= arrived:
		%From.text = ""
		%Time.text = ""
		%To.hide()
		%LinkBox.hide()
		%NavRow.hide()
		%BeatMeter.hide()
		%StartButton.visible = not _started
		%SpeedBox.visible = not _started
		if arrived == 0 and not _started:
			%Subject.text = "How to play"
			%Body.text = _instructions()
		elif emails.is_empty():
			%Subject.text = "Pop-ups incoming!"
			%Body.text = "Close each pop-up with the X in its title bar.\nAnything inside a pop-up is part of the ad."
		elif arrived < emails.size():
			%Subject.text = "No new messages"
			%Body.text = "Waiting for new mail...\n\nSafe link? Click it.\nPhishing? Delete it."
		else:
			%Subject.text = "No new messages"
			%Body.text = "That's everything!"
	else:
		var email := emails[i]
		email.read = true
		_color_row(i, false)
		%Subject.text = email.subject
		%From.text = "%s <%s>" % [email.sender, email.address]
		%Time.text = email.time
		%To.show()
		%NavRow.show()
		%BeatMeter.show()
		_set_meter_window(email)
		%StartButton.hide()
		%SpeedBox.hide()
		%Body.text = email.body
		%LinkBox.visible = email.kind != EmailGenerator.LinkKind.NONE
		%LinkPrompt.text = email.link_prompt
		link_button.text = email.link
		link_button.disabled = email.decided
	_update_buttons()

## How to play covers what this level has: emails, pop-ups, or both (the short pop-up rules then).
func _instructions() -> String:
	if emails.is_empty():
		return POPUP_HELP
	if popups.is_empty():
		return EMAIL_HELP
	return EMAIL_HELP.replace("\n\n", "\n") + "\n" + POPUP_SHORT # packed tighter to fit both

## the meter covers the beats from the latest arrival to the next one; the beat before the next is the click beat.
func _set_meter_window(email: Dictionary) -> void:
	var start := _arrival_list[arrived - 1]
	var end := _arrival_list[arrived] if arrived < emails.size() else start + 4
	end = mini(mini(end, start + 16), level_beats) # at most 4 bars, e.g. before a pop-up section
	beat_meter.set_window(start, end - 1, end)
	beat_meter.done = email.decided

## the next email still in the inbox after i, in the order they arrived (or arrived if none yet).
func _next_index(i: int) -> int:
	for j in range(i + 1, arrived):
		if not emails[j].deleted:
			return j
	return arrived

## the old email slides out to the left and email i slides in from the right, in under a third of a beat.
func _slide_to(i: int) -> void:
	if _sliding:
		_queued_slide = i
		return
	_sliding = true
	var view: Control = %EmailView
	var width: float = %EmailClip.size.x
	var half := conductor.seconds_per_beat() * 0.15
	var tween := create_tween()
	tween.tween_property(view, "position:x", -width, half).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func():
		open_email(i)
		view.position.x = width)
	tween.tween_property(view, "position:x", 0.0, half).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func():
		_sliding = false
		if _queued_slide >= 0:
			var next := _queued_slide
			_queued_slide = -1
			_slide_to(next))

## after a choice: catch up on older mail first; otherwise stay on this email if the next one lands
## within a beat (it'll replace this one on its beat), or show "waiting" if the player was early.
func _after_choice() -> void:
	var next := _next_index(current)
	if next < arrived:
		_slide_to(next)
	elif arrived >= emails.size() or conductor.time_until_beat(_arrival_list[arrived]) > conductor.seconds_per_beat() * 1.1:
		_slide_to(arrived)

func _update_buttons() -> void:
	%DeleteButton.disabled = current < 0 or current >= arrived or emails[current].decided
	if current < 0:
		%Counter.text = "%d messages, %d unread" % [_in_inbox_count(), _unread_count()]
	else:
		%Counter.text = "%d unread" % _unread_count()

# --- choices ---

func _on_link_pressed() -> void:
	if _finished or _sliding or current < 0 or current >= arrived:
		return
	var email := emails[current]
	if email.decided:
		return
	email.decided = true
	link_button.disabled = true
	if email.kind == EmailGenerator.LinkKind.SAFE:
		stats.safe_opened += 1
		feedback.show_good()
		_set_status("Safe link. Nice!")
		_count_good()
	else:
		stats.phish_clicked += 1
		_set_status("That link was a trap!")
		_hurt()
	beat_meter.done = true
	_update_buttons()
	_after_choice()

## deleting phishing is a catch; deleting a safe email costs health (you threw away real mail).
func _delete_current() -> void:
	if _finished or _sliding or current < 0 or current >= arrived:
		return
	var email := emails[current]
	if email.decided:
		return
	email.decided = true
	if email.kind == EmailGenerator.LinkKind.DANGEROUS:
		stats.phish_deleted += 1
		feedback.show_good()
		_set_status("Phish caught!")
		_count_good()
	else:
		stats.safe_deleted += 1
		_hurt()
		_set_status("That one was safe! You deleted real mail.")
	email.deleted = true
	_rows[current].hide()
	beat_meter.done = true
	_update_buttons()
	_after_choice()

## a correct choice: every heal_streak in a row gives back 1 health (the status bar says so).
func _count_good() -> void:
	_streak += 1
	if heal_streak > 0 and _streak % heal_streak == 0 and life_bar.heal(1) > 0:
		%StatusText.text += "  +1 health!"

func _hurt() -> void:
	_streak = 0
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
	if won and conductor.playing: # a part ends mid-song: fade the music out
		var fade := create_tween()
		fade.tween_property(conductor, "volume_db", -60.0, 2.0)
		fade.tween_callback(conductor.stop)
	else:
		conductor.stop()
	if won:
		%ResultTitle.text = "You survived the pop-ups!" if emails.is_empty() else "You survived the inbox!"
	else:
		%ResultTitle.text = "Computer compromised!"
	var lines: Array[String] = []
	if not emails.is_empty():
		lines.append("Safe links opened: %d\nPhishing emails deleted: %d\nDangerous links clicked: %d\nSafe emails deleted: %d\nMissed emails: %d" % [
			stats.safe_opened, stats.phish_deleted, stats.phish_clicked, stats.safe_deleted, stats.missed])
	if not popups.is_empty():
		lines.append("Pop-ups closed safely: %d\nAds clicked: %d\nPop-ups left open: %d" % [
			stats.popups_closed, stats.ads_clicked, stats.popups_missed])
	if not won:
		if not emails.is_empty():
			lines.append("Check the spelling, the numbers and the https://\nbefore you click.")
		if not popups.is_empty():
			lines.append("Close pop-ups with the X in their title bar.")
	%ResultMessage.text = "\n\n".join(lines)
	%NextButton.visible = won and _next_level_path() != ""
	%Blocker.show()
	%ResultWindow.show()
	%ResultWindow.center()
	if %NextButton.visible:
		%NextButton.grab_focus()
	else:
		%RetryButton.grab_focus()

## "Level 2" or "Level 1: Inbox", matching the Levels menu.
func level_title() -> String:
	return "Level %d" % level_number() + (": " + part_name if part_name != "" else "")

## 1-3 for the song's parts, 4 for the whole song.
func level_number() -> int:
	return part + 1 if part >= 0 else 4

## the level after this one, or "" after the whole song (the last level).
func _next_level_path() -> String:
	if part < 0:
		return ""
	var path := LEVEL_PATH % (level_number() + 1)
	return path if ResourceLoader.exists(path) else ""

func _next_level() -> void:
	get_tree().change_scene_to_file(_next_level_path())

func _go_home() -> void:
	get_tree().change_scene_to_file(HOME_SCENE)
