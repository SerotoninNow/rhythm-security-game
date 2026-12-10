class_name Conductor
extends AudioStreamPlayer
## plays the level's music and keeps the beat. it reads the time from the audio itself
## (not from frames), so beats stay in sync with what the player hears.
## a looping song keeps counting beats across loops.

signal beat(number: int) ## beat 0 is the first beat of the song.

@export var bpm := 120.0
@export var first_beat_offset := 0.0 ## seconds of silence before the song's first beat.
@export var loop := false ## play the song again from the start when it ends.

var song_time := 0.0 ## seconds since the first beat, counting loops.
var current_beat := -1

var _loops := 0
var _last_position := 0.0

func seconds_per_beat() -> float:
	return 60.0 / bpm

## from_seconds: where in the audio file to start (0 = the beginning).
func start(from_seconds := 0.0) -> void:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
		wav.loop_begin = 0
		wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
	elif "loop" in stream:
		stream.loop = loop
	_loops = 0
	_last_position = from_seconds
	# the first beat emitted is the one playback starts on
	current_beat = floori((from_seconds - first_beat_offset) / seconds_per_beat() + 0.001) - 1
	play(from_seconds)

## the time left until a beat, in seconds.
func time_until_beat(number: int) -> float:
	return number * seconds_per_beat() - song_time

func _process(_delta: float) -> void:
	if not playing:
		return
	var position := get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	if position < _last_position - 1.0: # the song looped back to the start
		_loops += 1
	_last_position = position
	song_time = _loops * stream.get_length() + position - first_beat_offset
	var now := floori(song_time / seconds_per_beat())
	while current_beat < now:
		current_beat += 1
		beat.emit(current_beat)
