extends Node
## things that last for the whole game: the player's random seed, the volume and the Slow/Fast and Immortality choices.
## all are saved to user://settings.cfg, so they're the same every time the game starts.
## the seed makes every level's random content (emails, links...) the same on every replay.

const SAVE_PATH := "user://settings.cfg"
const DEFAULT_VOLUME := 0.8

var player_seed := 0
var volume := DEFAULT_VOLUME: ## 0 to 1. setting it changes the Master bus right away.
	set(value):
		volume = clampf(value, 0.0, 1.0)
		var bus := AudioServer.get_bus_index("Master")
		AudioServer.set_bus_volume_db(bus, linear_to_db(volume))
		AudioServer.set_bus_mute(bus, volume <= 0.0)

var fast_mode := false ## Fast: twice as many emails, so less time to read each one.
var immortal := false ## Immortality: no health bar and no losing health (mistakes still flash red).

var _settings := ConfigFile.new()

func _ready() -> void:
	_settings.load(SAVE_PATH)
	if _settings.has_section_key("player", "seed"):
		player_seed = _settings.get_value("player", "seed")
	else:
		new_seed()
	volume = _settings.get_value("audio", "volume", DEFAULT_VOLUME)
	fast_mode = _settings.get_value("play", "fast_mode", false)
	immortal = _settings.get_value("play", "immortal", false)

## gives the player a new random seed, which changes the content of every level.
func new_seed() -> void:
	set_seed(randi())

## uses a seed the player typed in (0 to 4294967295), so they can replay or share a set of levels.
func set_seed(value: int) -> void:
	player_seed = clampi(value, 0, 0xFFFFFFFF)
	_settings.set_value("player", "seed", player_seed)
	_settings.save(SAVE_PATH)

func save_fast_mode() -> void:
	_settings.set_value("play", "fast_mode", fast_mode)
	_settings.save(SAVE_PATH)

func save_immortal() -> void:
	_settings.set_value("play", "immortal", immortal)
	_settings.save(SAVE_PATH)

func save_volume() -> void:
	_settings.set_value("audio", "volume", volume)
	_settings.save(SAVE_PATH)

## a random number generator that gives the same numbers every time, for this player and this level.
func rng_for(level_key: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%s" % [player_seed, level_key])
	return rng
