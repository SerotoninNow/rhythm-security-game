class_name DownloadPage
extends VBoxContainer
## Download dodge: a download page with one real download and fake ones, in shuffled spots.
## the real one has no Ad tag and is the file you came for. the fakes use one trick each:
##   "ad"         a button with a small Ad tag (and a program to install)
##   "double_ext" looks exactly like the real button, but the file is really a program (syllabus.pdf.exe)
##   "exe"        looks exactly like the real button, but it's the same name as a program (syllabus.exe)
## no real file is ever a program, so anything ending in .exe is fake.

signal chose(real: bool, trick: String) ## the player clicked an option. trick is "" for the real one.

const HEADING_SIZE := 24
const BUTTON_GREEN := Color(0.1, 0.65, 0.15)
const AD_TAG := Color(1, 0.85, 0.2)
const GREY_TEXT := Color(0.35, 0.35, 0.35)
const OPTION_WIDTH := 190 ## every option is this wide, so the buttons line up the same on every page.

var decided := false
var click_beat := 0

var _address: Label
var _heading: Label
var _about: Label
var _options: HBoxContainer
var _meter: BeatMeter

## makes count pages, dealt like a shuffled deck. options[i] is how many choices page i has (2 or 3).
static func generate(data: Dictionary, options: Array[int], rng: RandomNumberGenerator) -> Array[Dictionary]:
	var pages: Array = data.pages
	var out: Array[Dictionary] = []
	var deck: Array = []
	for i in options.size():
		if deck.is_empty():
			deck = range(pages.size())
			for j in range(deck.size() - 1, 0, -1): # seeded Fisher-Yates
				var k := rng.randi_range(0, j)
				var t = deck[j]
				deck[j] = deck[k]
				deck[k] = t
		var page: Dictionary = pages[deck.pop_back()].duplicate()
		var choices: Array[Dictionary] = [{"real": true, "trick": "", "button": "Download", "file": page.file}]
		var tricks := ["ad", "double_ext", "exe"]
		for f in options[i] - 1:
			var trick: String = tricks[rng.randi_range(0, tricks.size() - 1)]
			tricks.erase(trick) # each fake on a page uses a different trick
			choices.append(_make_fake(data, page, trick, rng))
		for j in range(choices.size() - 1, 0, -1): # shuffle the spots
			var k := rng.randi_range(0, j)
			var t = choices[j]
			choices[j] = choices[k]
			choices[k] = t
		page.choices = choices
		out.append(page)
	return out

static func _make_fake(data: Dictionary, page: Dictionary, trick: String, rng: RandomNumberGenerator) -> Dictionary:
	var pick := func(list: Array) -> String: return list[rng.randi_range(0, list.size() - 1)]
	var file: String = page.file
	match trick:
		"ad":
			return {"real": false, "trick": "ad", "button": pick.call(data.ad_buttons), "file": pick.call(data.ad_files)}
		"double_ext":
			return {"real": false, "trick": "double_ext", "button": "Download", "file": file + ".exe"}
		_: # exe: same name, but a program
			return {"real": false, "trick": "exe", "button": "Download", "file": file.get_basename() + ".exe"}

func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var address_row := HBoxContainer.new()
	address_row.add_theme_constant_override("separation", 6)
	add_child(address_row)
	var address_label := Label.new()
	address_label.text = "Address:"
	address_row.add_child(address_label)
	var address_box := PanelContainer.new()
	address_box.theme_type_variation = &"ListPanel"
	address_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	address_row.add_child(address_box)
	_address = Label.new()
	address_box.add_child(_address)

	var page := PanelContainer.new()
	page.theme_type_variation = &"ListPanel"
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(page)
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	page.add_child(margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	margin.add_child(body)
	_heading = Label.new()
	_heading.add_theme_font_size_override("font_size", HEADING_SIZE)
	body.add_child(_heading)
	_about = Label.new()
	_about.add_theme_color_override("font_color", GREY_TEXT)
	body.add_child(_about)
	var top_space := Control.new()
	top_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(top_space)
	_options = HBoxContainer.new()
	_options.alignment = BoxContainer.ALIGNMENT_CENTER
	_options.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_options.add_theme_constant_override("separation", 12)
	body.add_child(_options)
	var meter_space := Control.new()
	meter_space.custom_minimum_size.y = 16
	body.add_child(meter_space)
	_meter = BeatMeter.new()
	_meter.custom_minimum_size = Vector2(300, 22)
	_meter.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_meter)
	var bottom_space := Control.new()
	bottom_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(bottom_space)

## shows a page. its click beat is the beat before deadline (when the next page loads).
func show_page(page: Dictionary, arrive: int, deadline: int) -> void:
	decided = false
	click_beat = deadline - 1
	_address.text = " https://%s/download" % page.site
	_heading.text = "Download " + page.name
	_about.text = page.about
	for child in _options.get_children():
		child.queue_free()
	for choice: Dictionary in page.choices:
		_options.add_child(_make_option(choice))
	_meter.set_window(arrive, deadline - 1, deadline)
	_meter.done = false
	modulate = Color(1, 1, 1, 0.4)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.08)

## where timing judgments show: the middle of the meter.
func judgment_spot() -> Vector2:
	return _meter.get_global_rect().get_center()

func set_position_beats(beats: float) -> void:
	_meter.set_position_beats(beats)

func _make_option(choice: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.custom_minimum_size.x = OPTION_WIDTH
	var tag := Label.new() # the Ad tag (an empty line on the others keeps the buttons lined up)
	if choice.trick == "ad":
		tag.text = " Ad "
		var tag_style := StyleBoxFlat.new()
		tag_style.bg_color = AD_TAG
		tag.add_theme_stylebox_override("normal", tag_style)
		tag.add_theme_font_size_override("font_size", 12)
		tag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	else:
		tag.text = " "
		tag.add_theme_font_size_override("font_size", 12)
	box.add_child(tag)
	var button := Button.new()
	button.text = choice.button
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(150, 36)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# every download button is green; only the Ad tag and the file name give a fake away
	var style := StyleBoxFlat.new()
	style.bg_color = BUTTON_GREEN
	style.set_border_width_all(2)
	style.border_color = Color(0.05, 0.35, 0.05)
	button.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate()
	hover.bg_color = BUTTON_GREEN.lightened(0.15)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	for color in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(color, Color.WHITE)
	box.add_child(button)
	var file := Label.new() # wraps instead of widening the option, so long names never push the buttons around
	file.text = choice.file
	file.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	file.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	file.custom_minimum_size.x = OPTION_WIDTH
	box.add_child(file)
	button.pressed.connect(_on_chosen.bind(choice))
	return box

func _on_chosen(choice: Dictionary) -> void:
	if decided:
		return
	decided = true
	_meter.done = true
	for option in _options.get_children():
		var button: Button = option.get_child(1)
		button.disabled = true
	chose.emit(choice.real, choice.trick)
