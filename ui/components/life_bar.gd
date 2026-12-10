class_name LifeBar
extends PanelContainer
## the player's health, drawn like a Windows 98 progress bar: one navy block per point of life.
## a lost block flashes red, then empties.

signal emptied

@export var max_life := 10

const FULL := Color(0, 0, 0.502)
const HURT := Color(1, 0, 0)
const EMPTY := Color(1, 1, 1, 0)

var life := 10
var _blocks: Array[ColorRect] = []

func _ready() -> void:
	for i in max_life:
		var block := ColorRect.new()
		block.custom_minimum_size = Vector2(10, 14)
		block.mouse_filter = Control.MOUSE_FILTER_IGNORE
		%Blocks.add_child(block)
		_blocks.append(block)
	reset()

func reset() -> void:
	life = max_life
	for block in _blocks:
		block.color = FULL

func damage(amount := 1) -> void:
	if life <= 0:
		return
	var before := life
	life = maxi(life - amount, 0)
	for i in range(life, before):
		var block := _blocks[i]
		block.color = HURT
		var tween := create_tween()
		tween.tween_interval(0.25)
		tween.tween_property(block, "color", EMPTY, 0.25)
	if life == 0:
		emptied.emit()
