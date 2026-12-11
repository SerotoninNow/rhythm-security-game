class_name PopupLayer
extends Control
## the pop-up ads of Pop-up frenzy. each one lands on a beat at its own spot (from the player's seed).
## the only safe way out is the real X in its title bar. everything inside the pop-up is part of the ad:
## the picture, its button (even one that says "Close"), and the fake X sometimes drawn on the picture.
## a pop-up left open past its click beat stays open (missed); the level decides what too many open costs.

@export_range(0.1, 1.0) var spawn_area := 1.0 / 3.0 ## pop-ups land with their middle in this middle share of the screen (1/3 = the middle third).

signal closed_safely(click_beat: int, at: Vector2) ## the player used the real X. at: the pop-up's middle.
signal ad_clicked(what: String) ## "picture", "button" or "fake_x".
signal missed ## a pop-up's time ran out and it's still open.

const WINDOW := preload("res://ui/components/win98_window.tscn")
const GLYPH_CLOSE := preload("res://ui/textures/glyph_close.png")
const ADS_DIR := "res://levels/popups/ads/"
const AD_SCALE := 1.5 ## the 62x62 pictures are shown 1.5x as big (crisp, since the game draws at 2x).
const CLOSE_SIZE := Vector2(22, 18) ## the X buttons (real and fake) are a bit bigger than a normal window's, to be easier to hit.
const CLOSE_GLYPH_WIDTH := 12
const CAPTION_COLOR := Color(0.8, 0, 0)

var _open: Array[Dictionary] = [] ## each: window, meter, click_beat, deadline, late

## makes count pop-ups from the ad list, dealt like a shuffled deck, with tricks and spots from rng.
static func generate(data: Dictionary, count: int, rng: RandomNumberGenerator, fake_x_chance := 0.5, trick_button_chance := 0.4) -> Array[Dictionary]:
	var ads: Array = data.ads
	var tricks: Array = data.trick_buttons
	var out: Array[Dictionary] = []
	var deck: Array = []
	for i in count:
		if deck.is_empty():
			deck = range(ads.size())
			for j in range(deck.size() - 1, 0, -1): # seeded Fisher-Yates
				var k := rng.randi_range(0, j)
				var t = deck[j]
				deck[j] = deck[k]
				deck[k] = t
		var ad: Dictionary = ads[deck.pop_back()].duplicate()
		ad.fake_x = rng.randf() < fake_x_chance
		if rng.randf() < trick_button_chance:
			ad.button = tricks[rng.randi_range(0, tricks.size() - 1)]
		ad.spot = Vector2(rng.randf(), rng.randf())
		out.append(ad)
	return out

## a bigger X, the same for the real close button and the fake one, so neither gives the other away.
func _style_close(button: Button) -> void:
	button.custom_minimum_size = CLOSE_SIZE
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width", CLOSE_GLYPH_WIDTH)

func open_count() -> int:
	return _open.size()

## shows a pop-up. it should be closed by its click beat; deadline is when the next one lands.
func spawn(ad: Dictionary, arrive: int, deadline: int) -> void:
	var win: Win98Window = WINDOW.instantiate()
	win.dialog = true
	win.title = ad.title
	win.content_margin = 4
	add_child(win)
	_style_close(win.get_node("%CloseButton"))
	win.get_node("%TitleLabel").add_theme_font_size_override("font_size", 13) # fits more of the title in the narrower window
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	win.get_node("%Content").add_child(box)

	# everything in here is the ad: clicking anywhere on it is a trap
	var area := VBoxContainer.new()
	area.mouse_filter = Control.MOUSE_FILTER_STOP
	area.add_theme_constant_override("separation", 4)
	box.add_child(area)
	var picture := TextureRect.new()
	picture.texture = load(ADS_DIR + ad.image)
	picture.custom_minimum_size = picture.texture.get_size() * AD_SCALE
	picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(picture)
	var caption := Label.new()
	caption.text = ad.caption
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size.x = picture.custom_minimum_size.x
	caption.add_theme_color_override("font_color", CAPTION_COLOR)
	caption.add_theme_font_size_override("font_size", 14)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(caption)
	var button := Button.new()
	button.text = ad.button
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(80, 22)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	area.add_child(button)
	var entry := {"window": win, "click_beat": deadline - 1, "deadline": deadline, "late": false}
	area.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_resolve(entry, "picture"))
	button.pressed.connect(_resolve.bind(entry, "button"))
	if ad.fake_x: # looks exactly like the real close button
		var fake := Button.new()
		fake.theme_type_variation = &"CaptionButton"
		fake.icon = GLYPH_CLOSE
		fake.focus_mode = Control.FOCUS_NONE
		_style_close(fake)
		fake.size = CLOSE_SIZE
		fake.position = Vector2(picture.custom_minimum_size.x - CLOSE_SIZE.x - 2, 2)
		picture.add_child(fake)
		fake.pressed.connect(_resolve.bind(entry, "fake_x"))

	var meter := BeatMeter.new()
	meter.custom_minimum_size = Vector2(picture.custom_minimum_size.x, 16)
	meter.click_box_width = 40
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(meter)
	meter.set_window(arrive, deadline - 1, deadline)
	entry.meter = meter
	win.close_requested.connect(_resolve.bind(entry, "closed"))
	_open.append(entry)

	# its own spot, then a quick pop
	win.reset_size()
	# its middle lands somewhere in the middle spawn_area of the screen, kept fully on screen
	var middle := size * (0.5 - spawn_area / 2.0) + size * spawn_area * (ad.spot as Vector2)
	win.position = (middle - win.size / 2.0).clamp(Vector2.ZERO, (size - win.size).max(Vector2.ZERO)).floor()
	win.pivot_offset = win.size / 2.0
	win.scale = Vector2.ONE * 0.6
	win.create_tween().tween_property(win, "scale", Vector2.ONE, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## keeps the meters in time with the song.
func set_position_beats(beats: float) -> void:
	for entry in _open:
		entry.meter.set_position_beats(beats)

## call on every beat. returns true if an open pop-up's click beat is this beat (for the click tick).
func on_beat(number: int) -> bool:
	var cue := false
	for entry in _open:
		if entry.late:
			continue
		if number >= entry.deadline:
			entry.late = true
			entry.meter.hide()
			missed.emit()
		elif number == entry.click_beat:
			cue = true
	return cue

## closes every open pop-up without scoring it (the level is over).
func clear_all() -> void:
	for entry in _open.duplicate():
		_resolve(entry, "cleared")

func _resolve(entry: Dictionary, how: String) -> void:
	if not _open.has(entry):
		return
	_open.erase(entry)
	var win: Win98Window = entry.window
	var tween := win.create_tween()
	tween.tween_property(win, "scale", Vector2.ONE * 0.6, 0.06)
	tween.tween_callback(win.queue_free)
	if how == "closed":
		closed_safely.emit(entry.click_beat, win.get_global_rect().get_center())
	elif how != "cleared":
		ad_clicked.emit(how)
