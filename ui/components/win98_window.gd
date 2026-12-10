@tool
class_name Win98Window
extends PanelContainer
## a Windows 98 style window: a grey frame with a navy title bar and minimize / maximize / close buttons.
## put its contents under %Content. drag it around by the title bar; it stays inside its parent.

signal minimize_requested
signal close_requested

const GLYPH_MAXIMIZE := preload("res://ui/textures/glyph_maximize.png")
const GLYPH_RESTORE := preload("res://ui/textures/glyph_restore.png")

@export var title := "Window": ## the text in the title bar.
	set(value):
		title = value
		if is_node_ready():
			%TitleLabel.text = value

@export var can_maximize := true: ## when off, the maximize button is greyed out like in Windows.
	set(value):
		can_maximize = value
		if is_node_ready():
			%MaximizeButton.disabled = not value

@export var dialog := false: ## dialogs only have a close button, like Windows 98 message boxes.
	set(value):
		dialog = value
		if is_node_ready():
			_update_caption_buttons()

@export var content_margin := 12: ## space between the frame and the contents.
	set(value):
		content_margin = value
		if is_node_ready():
			_update_content_margin()

var maximized := false
var _restore_rect := Rect2()
var _dragging := false
var _drag_offset := Vector2.ZERO

func _ready() -> void:
	%TitleLabel.text = title
	%MaximizeButton.disabled = not can_maximize
	_update_caption_buttons()
	_update_content_margin()
	if Engine.is_editor_hint():
		return
	%MinimizeButton.pressed.connect(minimize_requested.emit)
	%MaximizeButton.pressed.connect(toggle_maximized)
	%CloseButton.pressed.connect(close_requested.emit)
	%TitleBar.gui_input.connect(_on_title_bar_input)
	var parent := get_parent_control()
	if parent:
		parent.resized.connect(_on_parent_resized)

## puts the window in the middle of its parent, at its smallest size.
func center() -> void:
	reset_size()
	position = ((_parent_size() - size) / 2.0).floor()

func toggle_maximized() -> void:
	if not can_maximize or dialog:
		return
	set_maximized(not maximized)

## fills the parent (or goes back to the old size). works even when the maximize button is hidden.
func set_maximized(on: bool) -> void:
	if on == maximized:
		return
	maximized = on
	if maximized:
		_restore_rect = Rect2(position, size)
		position = Vector2.ZERO
		size = _parent_size()
	else:
		size = _restore_rect.size
		position = _restore_rect.position
		_keep_inside_parent()
	%MaximizeButton.icon = GLYPH_RESTORE if maximized else GLYPH_MAXIMIZE

func _update_content_margin() -> void:
	for side in ["left", "top", "right", "bottom"]:
		%Content.add_theme_constant_override("margin_" + side, content_margin)

func _update_caption_buttons() -> void:
	for button in [%MinimizeButton, %MinimizeGap, %MaximizeButton, %Gap]:
		button.visible = not dialog

func _on_title_bar_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			toggle_maximized()
		elif not maximized:
			_dragging = event.pressed
			_drag_offset = event.global_position - global_position
	elif event is InputEventMouseMotion and _dragging:
		global_position = event.global_position - _drag_offset
		_keep_inside_parent()

func _on_parent_resized() -> void:
	if maximized:
		position = Vector2.ZERO
		size = _parent_size()
	else:
		_keep_inside_parent()

func _keep_inside_parent() -> void:
	position = position.clamp(Vector2.ZERO, (_parent_size() - size).max(Vector2.ZERO)).floor()

func _parent_size() -> Vector2:
	var parent := get_parent_control()
	return parent.size if parent else get_viewport_rect().size
