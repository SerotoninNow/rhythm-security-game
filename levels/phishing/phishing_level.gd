extends Control
## the phishing levels: a Windows 98 mail client, played to the song.
## levels 1-3 each play one part of the song (its song map's "parts"); level 4 (part = -1) plays all of it.
## the song is the one chosen on the main menu (GameState.song); each has its own song map.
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
## the emails come from the player's seed, so every replay has the same links in the same places.
##
## sections marked "popup" in the song map send pop-up ads instead (see PopupLayer): close each one with
## the X in its own title bar before its click beat. clicking anything inside it hurts; too many open hurts.
## sections marked "download" load download pages (see DownloadPage): click the real download before CLICK!.

const HOME_SCENE := "res://scenes/menus/home_screen.tscn"
const LEVEL_KEY := "phishing"
const LEVEL_PATH := "res://levels/phishing/level_%d.tscn" ## levels 1-3 are parts 0-2, level 4 is the whole song.

@export var templates: JSON = preload("res://levels/phishing/emails.json")
@export var popup_data: JSON = preload("res://levels/popups/popups.json")
@export var download_data: JSON = preload("res://levels/downloads/downloads.json")
@export var part := 0 ## which part of the song to play (0, 1, 2 from song_map.json), or -1 for the whole song (level 4).
@export_group("Difficulty")
@export_range(0.0, 1.0) var link_chance := 1.0 ## how often an email has a link.
@export_range(0.0, 1.0) var danger_chance := 0.5 ## how often a link is dangerous.
@export var heal_streak := 2 ## this many correct choices in a row gives back 1 health. 0 turns it off.
@export var popup_limit := 3 ## more open pop-ups than this costs health when the next one lands. 0 turns it off.
@export_group("Score")
@export var perfect_points := 100 ## clicked in the first 3/4 of the CLICK! beat.
@export var early_points := 50 ## clicked while the READ bar was still filling.
@export var slow_points := 50 ## clicked in the last 1/4 of the CLICK! beat (or later, for a pop-up).
@export var multiplier_step := 0.2 ## Fast: each Perfect in a row adds this to the multiplier (Early or Slow resets it)...
@export var max_multiplier := 2.0 ## ...up to this.
@export var slow_multiplier_step := 0.1 ## the same in Slow mode...
@export var slow_max_multiplier := 1.5 ## ...up to this.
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

const DOWNLOAD_HELP := """Download pages load on the beat. Click the real download before CLICK!
The real one is the file you came for, and it never ends in .exe.

Fake downloads to dodge:
-  a button with a small Ad tag   (DOWNLOAD NOW)
-  the right file, but secretly a program   (bio101_syllabus.pdf.exe)
-  the right name, but a program   (bio101_syllabus.exe)
Wrong costs health; 2 right in a row heals 1."""

const DOWNLOAD_SHORT := """Downloads: pick the one with no Ad tag that doesn't end in .exe."""

const POPUP_SHORT := """Pop-ups: close them with the X in their title bar. Anything inside one is part of the ad."""

const READ_COLOR := Color(0.35, 0.35, 0.35) ## the unpicked Slow/Fast word.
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
@onready var download_view: DownloadPage = %DownloadView

var emails: Array[Dictionary] = [] ## every email in the level, in the order they arrive.
var arrived := 0 ## how many of them have arrived so far.
var current := -1 ## the open email. -1 is none yet; arrived (one past the last) is "waiting for new mail".
var level_beats := 0 ## the level ends on this beat.
var start_beat := 0 ## the level's first beat. parts after the first start the music a bar earlier, for the count-in.
var part_name := "F1n4l3" ## shown after the level number, like the Levels menu.
var popups: Array[Dictionary] = [] ## every pop-up in the level, in the order they land.
var downloads: Array[Dictionary] = [] ## every download page in the level, in the order they load.
var stats := {"safe_opened": 0, "phish_deleted": 0, "phish_clicked": 0, "safe_deleted": 0, "missed": 0,
		"popups_closed": 0, "ads_clicked": 0, "popups_missed": 0,
		"real_downloads": 0, "fake_downloads": 0, "downloads_missed": 0}

var _arrival_beats := {} ## beat number -> true, for each beat a new email lands on.
var _arrival_list: Array[int] = [] ## the same beats, in order: email i lands on _arrival_list[i].
var _section_starts := {} ## beat number -> section, for status messages.
var _popup_list: Array[int] = [] ## the beats pop-ups land on: pop-up i lands on _popup_list[i].
var _popups_shown := 0
var _download_list: Array[int] = [] ## the beats download pages load on.
var _download_options: Array[int] = [] ## how many choices each page has.
var _downloads_shown := 0
var _page_deadline := 0 ## the beat the open download page runs out.
var _cleared := false ## everything has run out before the level ends: the screen is left empty.
var _streak := 0 ## correct choices in a row, for healing. a mistake or a miss starts it over.
var score := 0
var _combo := 0 ## Perfects counted toward the multiplier. Early or Slow resets it anywhere; a mistake or a miss
		## resets it on emails and downloads, but not on pop-ups, so it keeps building there.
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
	mail_window.title = level_title() # matches the Levels menu
	mail_window.close_requested.connect(get_tree().quit) # it's the game's window frame, so close quits
	%BackButton.pressed.connect(_on_back_pressed)
	%DeleteButton.pressed.connect(_delete_current)
	%StartButton.pressed.connect(_start)
	%SpeedToggle.button_pressed = GameState.fast_mode
	%SpeedToggle.toggled.connect(_on_speed_toggled)
	%SlowLabel.gui_input.connect(_on_speed_label_input.bind(false))
	%FastLabel.gui_input.connect(_on_speed_label_input.bind(true))
	%ImmortalToggle.button_pressed = GameState.immortal
	%ImmortalToggle.toggled.connect(_on_immortal_toggled)
	%ImmortalOffLabel.gui_input.connect(_on_immortal_label_input.bind(false))
	%ImmortalOnLabel.gui_input.connect(_on_immortal_label_input.bind(true))
	_show_immortal()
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
	download_view.chose.connect(_on_download_chosen)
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
	if emails.is_empty() and downloads.is_empty():
		open_email(0) # a pop-up-only level swaps How to play for a short reminder
	_update_back_button()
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
	_download_list.clear()
	_download_options.clear()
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
	downloads = DownloadPage.generate(download_data.data, _download_options, GameState.rng_for(LEVEL_KEY + ":downloads"))
	var kept_downloads: Array[Dictionary] = []
	var download_beats: Array[int] = []
	for i in _download_list.size():
		if _download_list[i] >= start_beat and _download_list[i] < level_beats:
			kept_downloads.append(downloads[i])
			download_beats.append(_download_list[i])
	downloads = kept_downloads
	_download_list = download_beats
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

# --- Immortality ---

func _on_immortal_toggled(on: bool) -> void:
	if _started:
		return
	GameState.immortal = on
	GameState.save_immortal()
	_show_immortal()

func _on_immortal_label_input(event: InputEvent, on: bool) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		%ImmortalToggle.button_pressed = on

## Immortality hides the health bar; mistakes still flash red and shake, they just cost nothing.
func _show_immortal() -> void:
	var on := GameState.immortal
	%ImmortalOffLabel.add_theme_color_override("font_color", READ_COLOR if on else SPEED_ON_COLOR)
	%ImmortalOnLabel.add_theme_color_override("font_color", SPEED_ON_COLOR if on else READ_COLOR)
	life_bar.visible = not on
	%LifeGap.visible = not on

## the best score for this level, song and speed, beside the points counter.
func _show_high_score() -> void:
	var best := GameState.high_score(level_number())
	%HighScoreLabel.text = "Best: %d" % best if best > 0 else ""

func _show_speed() -> void:
	_show_high_score()
	var fast := GameState.fast_mode
	%SlowLabel.add_theme_color_override("font_color", READ_COLOR if fast else SPEED_ON_COLOR)
	%FastLabel.add_theme_color_override("font_color", SPEED_ON_COLOR if fast else READ_COLOR)
	%SpeedHint.text = ("Fast: twice as much. In the drops, 1 beat to read and 1 to click." if fast
			else "Slow: in the drops, one per bar with time to read it.")

## turns the song map's sections into the beats that emails arrive on.
## Fast halves the gap between emails (never below 2 beats: 1 to read, 1 to click).
func _read_song_map() -> void:
	var map: Dictionary = GameState.song_map() # the song chosen on the main menu
	var music := load(map.music) as AudioStream
	if conductor.stream != music:
		conductor.stream = music
	conductor.bpm = map.bpm
	conductor.first_beat_offset = map.first_beat_offset
	var song_beats := int(map.length_bars) * 4
	start_beat = 0
	level_beats = song_beats
	part_name = "F1n4l3"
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
			"download": # calm and very fast pages have 2 choices, the rest 3
				for beat in range(start, end, every):
					_download_list.append(beat)
					_download_options.append(2 if every >= 8 or every <= 2 else 3)

func _process(_delta: float) -> void:
	var beats := conductor.song_time / conductor.seconds_per_beat()
	if beat_meter.is_visible_in_tree():
		beat_meter.set_position_beats(beats)
	popup_layer.set_position_beats(beats)
	if download_view.visible:
		download_view.set_position_beats(beats)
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
	if not _cleared and _all_delivered() and number >= _last_deadline():
		_clear_screen()
	var popup_cue := popup_layer.on_beat(number)
	var page_cue := download_view.visible and not download_view.decided and number == download_view.click_beat
	if _downloads_shown < downloads.size() and _download_list[_downloads_shown] == number:
		_show_next_download()
	elif _popups_shown < popups.size() and _popup_list[_popups_shown] == number:
		_show_next_popup()
	elif _arrival_beats.has(number) and arrived < emails.size():
		_deliver_next_email()
	elif click_cue_sound and (popup_cue or page_cue or (number == beat_meter.click_beat and beat_meter.is_visible_in_tree() and not beat_meter.done)):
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
	%NewMailSound.play()
	download_view.hide()
	%EmailClip.show()
	# the new email replaces whatever is open, on the beat
	if current < i:
		_miss_open_email()
	_slide_to(i)
	_update_buttons()

## the open email (if any) ran out without a choice: it counts as missed.
func _miss_open_email() -> void:
	if current >= 0 and current < arrived and not emails[current].decided:
		emails[current].decided = true
		stats.missed += 1
		_streak = 0
		_combo = 0
		_set_status("Too slow! That one got away.")

func _all_delivered() -> bool:
	return arrived >= emails.size() and _popups_shown >= popups.size() and _downloads_shown >= downloads.size()

## the beat the last thing given to the player runs out.
func _last_deadline() -> int:
	var last := 0
	if not downloads.is_empty():
		last = maxi(last, _page_deadline)
	if not popups.is_empty():
		last = maxi(last, mini(_popup_list.back() + 4, level_beats))
	if not emails.is_empty():
		last = maxi(last, beat_meter.end_beat)
	return last

## nothing left to do before the level ends: empty the screen (an unchosen page or email counts as missed).
func _clear_screen() -> void:
	_cleared = true
	popup_layer.clear_all()
	if download_view.visible:
		if not download_view.decided:
			stats.downloads_missed += 1
			_streak = 0
			_combo = 0
			_set_status("Too slow! That page got away.")
		download_view.hide()
	else:
		_miss_open_email()
	%EmailClip.show()
	open_email(arrived)

# --- downloads ---

## the next page replaces the open one on its beat, chosen or not (an unchosen page counts as missed).
func _show_next_download() -> void:
	var i := _downloads_shown
	_downloads_shown += 1
	if download_view.visible and not download_view.decided:
		stats.downloads_missed += 1
		_streak = 0
		_combo = 0
		_set_status("Too slow! That page got away.")
	var arrive := _download_list[i]
	var deadline := _download_list[i + 1] if i + 1 < _download_list.size() else mini(arrive + 4, level_beats)
	popup_layer.clear_all() # pop-ups left over from before don't follow you onto the download pages
	%EmailClip.hide()
	download_view.show()
	_page_deadline = mini(deadline, arrive + 16)
	download_view.show_page(downloads[i], arrive, _page_deadline)
	%NewMailSound.play()

func _on_download_chosen(real: bool, trick: String) -> void:
	if _finished:
		return
	if real:
		stats.real_downloads += 1
		_judge(download_view.click_beat, download_view.judgment_spot())
		_set_status("That's the real download. Nice!")
		_count_good()
		return
	stats.fake_downloads += 1
	_combo = 0
	match trick:
		"ad": _set_status("That was an ad! Look for the Ad tag.")
		_: _set_status("That file was a program in disguise (.exe)!")
	_hurt()

# --- pop-ups ---

func _show_next_popup() -> void:
	var i := _popups_shown
	_popups_shown += 1
	var arrive := _popup_list[i]
	var deadline := _popup_list[i + 1] if i + 1 < _popup_list.size() else mini(arrive + 4, level_beats)
	popup_layer.spawn(popups[i], arrive, deadline)
	if %EmailClip.visible and current < arrived: # the pop-ups take over from the inbox (Finale)
		_miss_open_email()
		open_email(arrived)
	_update_buttons()
	%PopupSound.play()
	if popup_limit > 0 and popup_layer.open_count() > popup_limit:
		_set_status("Too many pop-ups! Close them faster.")
		_hurt()

func _on_popup_closed(click_beat: int, at: Vector2) -> void:
	stats.popups_closed += 1
	_judge(click_beat, at)
	_set_status("Closed it the safe way!")
	_update_buttons()
	_count_good()

func _on_ad_clicked(what: String) -> void:
	stats.ads_clicked += 1
	match what:
		"fake_x": _set_status("That X was fake! Use the X in the title bar.")
		"button": _set_status("That button was part of the ad!")
		_: _set_status("You clicked the ad!")
	_hurt()
	_update_buttons()

func _on_popup_missed() -> void:
	stats.popups_missed += 1
	_streak = 0

# --- emails ---

## each email arrives a few minutes after the last, starting in the morning.
func _add_times(rng: RandomNumberGenerator) -> void:
	var minutes := 9 * 60 + rng.randi_range(0, 20)
	for email in emails:
		var hour := (minutes / 60) % 12
		email.time = "%d:%02d %s" % [12 if hour == 0 else hour, minutes % 60, "PM" if minutes >= 12 * 60 else "AM"]
		email.deleted = false
		email.decided = false
		minutes += rng.randi_range(1, 4)

# --- reading ---

## opens email i. i == arrived means "the next one hasn't come yet": show a waiting screen,
## and the email opens by itself when it lands.
func open_email(i: int) -> void:
	if _finished:
		return
	current = i
	_update_back_button()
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
		elif _cleared:
			%Subject.text = ""
			%Body.text = ""
		elif not popups.is_empty() and arrived >= emails.size() and (emails.is_empty() or _popups_shown > 0):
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
	var kinds := [not emails.is_empty(), not popups.is_empty(), not downloads.is_empty()].count(true)
	if kinds <= 1:
		if not popups.is_empty():
			return POPUP_HELP
		if not downloads.is_empty():
			return DOWNLOAD_HELP
		return EMAIL_HELP
	var text: String = EMAIL_HELP.replace("\n\n", "\n") if not emails.is_empty() else ""
	for extra in [[popups, POPUP_SHORT], [downloads, DOWNLOAD_SHORT]]:
		if not (extra[0] as Array).is_empty():
			text += ("\n" if text != "" else "") + extra[1]
	return text # packed tighter to fit everything

## the meter covers the beats from the latest arrival to the next one; the beat before the next is the click beat.
func _set_meter_window(email: Dictionary) -> void:
	var start := _arrival_list[arrived - 1]
	var end := _arrival_list[arrived] if arrived < emails.size() else start + 4
	end = mini(mini(end, start + 16), level_beats) # at most 4 bars, e.g. before a pop-up section
	beat_meter.set_window(start, end - 1, end)
	beat_meter.done = email.decided

## the next email not yet deleted after i, in the order they arrived (or arrived if none yet).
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

## "< Menu" only on How to play (back to the main menu); hidden once the level starts.
func _update_back_button() -> void:
	%BackButton.visible = not _started
	%BackButton.text = "< Menu"

func _on_back_pressed() -> void:
	if not _started:
		_go_home()

func _update_buttons() -> void:
	%DeleteButton.disabled = current < 0 or current >= arrived or emails[current].decided
	%Counter.text = "x%.1f   %06d pts" % [multiplier(), score]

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
		_judge(beat_meter.click_beat, beat_meter.get_global_rect().get_center())
		_set_status("Safe link. Nice!")
		_count_good()
	else:
		stats.phish_clicked += 1
		_combo = 0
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
		_judge(beat_meter.click_beat, beat_meter.get_global_rect().get_center())
		_set_status("Phish caught!")
		_count_good()
	else:
		stats.safe_deleted += 1
		_combo = 0
		_hurt()
		_set_status("That one was safe! You deleted real mail.")
	email.deleted = true
	beat_meter.done = true
	_update_buttons()
	_after_choice()

# --- score ---

func multiplier() -> float:
	if GameState.fast_mode:
		return minf(1.0 + multiplier_step * _combo, max_multiplier)
	return minf(1.0 + slow_multiplier_step * _combo, slow_max_multiplier)

## scores a correct answer by when it came, relative to its CLICK! beat:
## Early before it, Perfect in its first 3/4, Slow after that.
## Perfect is multiplied and builds the multiplier; Early and Slow score flat and reset it.
func _judge(click_beat: int, at: Vector2) -> void:
	var beats := conductor.song_time / conductor.seconds_per_beat()
	var text := "Perfect!"
	var color := Color(1, 0.85, 0.1)
	var points := perfect_points
	if beats < click_beat:
		text = "Early"
		color = Color(0.45, 0.75, 1)
		points = early_points
	elif beats >= click_beat + 0.75:
		text = "Slow"
		color = Color(1, 0.55, 0.15)
		points = slow_points
	if text == "Perfect!":
		points = roundi(points * multiplier())
		_combo += 1
	else:
		_combo = 0
	score += points
	feedback.show_judgment("%s +%d" % [text, points], color, at)
	_update_buttons()

## a correct choice: every heal_streak in a row gives back 1 health (the status bar says so).
func _count_good() -> void:
	_streak += 1
	if heal_streak > 0 and not GameState.immortal and _streak % heal_streak == 0 and life_bar.heal(1) > 0:
		%StatusText.text += "  +1 health!"

func _hurt() -> void:
	_streak = 0
	feedback.show_hurt()
	_shake()
	_update_buttons.call_deferred() # the multiplier may have reset
	if not GameState.immortal: # Immortality keeps the red flash and shake, but costs nothing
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
		var kinds := [not emails.is_empty(), not popups.is_empty(), not downloads.is_empty()]
		if kinds.count(true) > 1:
			%ResultTitle.text = "You survived it all!"
		elif kinds[1]:
			%ResultTitle.text = "You survived the pop-ups!"
		elif kinds[2]:
			%ResultTitle.text = "You dodged the fakes!"
		else:
			%ResultTitle.text = "You survived the inbox!"
	else:
		%ResultTitle.text = "Computer compromised!"
	var lines: Array[String] = ["Score: %d pts" % score]
	if GameState.immortal:
		lines[0] += "  (Immortality on: high scores off)"
	elif GameState.submit_score(level_number(), score):
		lines[0] += "  New high score!"
	else:
		lines[0] += "  (best: %d)" % GameState.high_score(level_number())
	if not emails.is_empty():
		lines.append("Safe links opened: %d\nPhishing emails deleted: %d\nDangerous links clicked: %d\nSafe emails deleted: %d\nMissed emails: %d" % [
			stats.safe_opened, stats.phish_deleted, stats.phish_clicked, stats.safe_deleted, stats.missed])
	if not popups.is_empty():
		lines.append("Pop-ups closed safely: %d\nAds clicked: %d\nPop-ups left open: %d" % [
			stats.popups_closed, stats.ads_clicked, stats.popups_missed])
	if not downloads.is_empty():
		lines.append("Real downloads: %d\nFake downloads clicked: %d\nPages missed: %d" % [
			stats.real_downloads, stats.fake_downloads, stats.downloads_missed])
	if not won:
		if not emails.is_empty():
			lines.append("Check the spelling, the numbers and the https://\nbefore you click.")
		if not popups.is_empty():
			lines.append("Close pop-ups with the X in their title bar.")
		if not downloads.is_empty():
			lines.append("Skip anything with an Ad tag or ending in .exe.")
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
