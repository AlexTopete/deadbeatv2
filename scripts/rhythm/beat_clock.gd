extends Node
## relojk centralizado y sincronizado al motor 

signal track_started(track: TrackConfig)
signal track_stopped()
signal track_looped(loop_count: int)
## Fires during negative pre-roll/latency count-in (e.g. -4, -3, -2, -1).
signal count_in_beat(beat_index: int)
signal on_beat(beat_index: int, beat_in_measure: int)
signal off_beat(beat_index: int, beat_in_measure: int)
signal step_tick(step_index: int, step_in_measure: int, is_on_beat: bool, is_off_beat: bool)
signal measure_tick(measure_index: int)

const MAX_CATCHUP_STEPS := 4
const LOOP_WRAP_THRESHOLD_SEC := 0.5
const MUSIC_BUS := &"Music"

#Read-only runtime state
var active_track: TrackConfig = null
## latencia del hardware en ms (+ values delay the beat to match late audio, e.g. Bluetooth).
var user_latency_ms: float = 0.0
var is_running: bool = false
var is_paused: bool = false

var song_time: float = 0.0
var song_beat: float = 0.0
var song_step: float = 0.0
## Continuous sawtooth phase in [0.0, 1.0): 0.0 = exact beat crossing.
var on_beat_phase: float = 0.0
## Continuous sawtooth phase in [0.0, 1.0): 0.0 = exact half-beat crossing.
var off_beat_phase: float = 0.0

var current_beat: int = -1
var current_step: int = -1
var current_measure: int = -1
var loop_count: int = 0

var seconds_per_beat: float = 0.5
var seconds_per_step: float = 0.125

#Internals
var _player: AudioStreamPlayer
var _prev_song_time: float = -INF
var _last_raw_playback_pos: float = 0.0
var _last_step: int = -1
var _last_beat: int = -1
var _last_measure: int = -1
var _last_continuous_off_beat: int = -1
var _last_count_in_beat: int = 0


func _ready() -> void:
	user_latency_ms = AudioCalibration.load_user_latency_ms()

	_player = AudioStreamPlayer.new()
	_player.name = "MusicPlayer"
	_player.bus = MUSIC_BUS
	_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	_player.finished.connect(_on_audio_finished)
	add_child(_player)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		# Prevent a bogus jitter clamp or catch-up burst right after pause transitions.
		_prev_song_time = -INF


# API PUBLICA

func play_track(track: TrackConfig, start_paused: bool = false) -> bool:
	if track == null:
		push_error("BeatClock.play_track called with null TrackConfig.")
		return false

	var errors := track.get_validation_errors()
	if not errors.is_empty():
		push_error("Invalid TrackConfig '%s': %s" % [track.track_id, "; ".join(errors)])
		return false

	active_track = track
	seconds_per_beat = track.get_seconds_per_beat()
	seconds_per_step = track.get_seconds_per_step()
	loop_count = 0
	is_running = true
	is_paused = start_paused

	_reset_counters()

	_player.stop()
	_player.stream = track.audio_stream
	_player.stream_paused = start_paused
	_player.play(0.0)

	track_started.emit(track)
	return true


func stop_track() -> void:
	if not is_running and not _player.playing:
		return
	_player.stop()
	_player.stream_paused = false
	is_running = false
	is_paused = false
	_reset_counters()
	track_stopped.emit()


func restart_track() -> void:
	if active_track == null:
		return
	play_track(active_track, false)


func set_paused(paused: bool) -> void:
	if not is_running or is_paused == paused:
		return
	is_paused = paused
	_player.stream_paused = paused
	if not paused:
		_prev_song_time = -INF


func set_user_latency_ms(latency_ms: float, save_to_disk: bool = true) -> void:
	user_latency_ms = clampf(
		latency_ms,
		AudioCalibration.MIN_LATENCY_MS,
		AudioCalibration.MAX_LATENCY_MS
	)
	# dejar que song_time se mueva adelante o atars inmediatamente cuando se configura la latencia en vivo
	_prev_song_time = -INF
	if save_to_disk:
		AudioCalibration.save_user_latency_ms(user_latency_ms)


func get_output_latency_ms() -> float:
	return AudioServer.get_output_latency() * 1000.0


# Core clock tick (corre en _process, nunca _physics_process)

func _process(_delta: float) -> void:
	if not is_running or is_paused or active_track == null or not _player.playing:
		return

	var raw_pos := _player.get_playback_position()

	# Detect seamless stream loop wrap (e.g., OGG with Loop enabled in Import settings).
	if raw_pos < _last_raw_playback_pos - LOOP_WRAP_THRESHOLD_SEC:
		_handle_loop_wrap()
	_last_raw_playback_pos = raw_pos

	# Godot official audio-sync formula.
	var computed_time := (
		raw_pos
		+ AudioServer.get_time_since_last_mix()
		- AudioServer.get_output_latency()
		- active_track.song_offset_sec
		- (user_latency_ms / 1000.0)
	)

	# Guard against rare backward jitter between audio mix buffers.
	if computed_time < _prev_song_time:
		song_time = _prev_song_time
	else:
		song_time = computed_time
		_prev_song_time = song_time

	# Continuous timing & phases (smooth even while song_time < 0.0 during pre-roll).
	song_beat = song_time / seconds_per_beat
	song_step = song_time / seconds_per_step
	on_beat_phase = fposmod(song_beat, 1.0)
	off_beat_phase = fposmod(song_beat + 0.5, 1.0)

	# Handle pre-roll / negative latency startup window.
	if song_time < 0.0:
		var neg_beat := floori(song_beat)
		if neg_beat < 0 and neg_beat != _last_count_in_beat:
			_last_count_in_beat = neg_beat
			count_in_beat.emit(neg_beat)
		return

	_advance_discrete_grid()


func _advance_discrete_grid() -> void:
	var target_step := floori(song_step)
	var steps_per_beat := active_track.steps_per_beat
	var steps_per_measure := active_track.get_steps_per_measure()
	var has_exact_off_beat := active_track.get_effective_off_beat_step() >= 0

	# Cap catch-up on massive hitches (e.g., Alt-Tab / debugger breakpoint).
	if target_step - _last_step > MAX_CATCHUP_STEPS:
		_last_step = target_step - 1
		@warning_ignore("integer_division")
		_last_beat = (_last_step / steps_per_beat) if _last_step >= 0 else -1
		@warning_ignore("integer_division")
		_last_measure = (_last_step / steps_per_measure) if _last_step >= 0 else -1
		if not has_exact_off_beat:
			_last_continuous_off_beat = floori(song_beat - 0.5) - 1

	while _last_step < target_step:
		_last_step += 1
		current_step = _last_step

		var step_in_measure := posmod(current_step, steps_per_measure)
		var is_on := active_track.is_step_on_beat(current_step)
		var is_off := active_track.is_step_off_beat(current_step)

		step_tick.emit(current_step, step_in_measure, is_on, is_off)

		if is_on:
			@warning_ignore("integer_division")
			var beat_idx := current_step / steps_per_beat
			if beat_idx > _last_beat:
				_last_beat = beat_idx
				current_beat = beat_idx
				var beat_in_measure := posmod(beat_idx, active_track.beats_per_measure)
				if beat_in_measure == 0:
					@warning_ignore("integer_division")
					var measure_idx := beat_idx / active_track.beats_per_measure
					if measure_idx > _last_measure:
						_last_measure = measure_idx
						current_measure = measure_idx
						measure_tick.emit(measure_idx)
				on_beat.emit(beat_idx, beat_in_measure)

		if has_exact_off_beat and is_off:
			@warning_ignore("integer_division")
			var off_beat_idx := current_step / steps_per_beat
			var off_beat_in_measure := posmod(off_beat_idx, active_track.beats_per_measure)
			off_beat.emit(off_beat_idx, off_beat_in_measure)

	# Fallback for odd subdivisions (e.g., triplets with off_beat_step_index == -1):
	# still guarantees a steady half-beat off_beat pulse.
	if not has_exact_off_beat and song_beat >= 0.5:
		var target_off := floori(song_beat - 0.5)
		if target_off - _last_continuous_off_beat > MAX_CATCHUP_STEPS:
			_last_continuous_off_beat = target_off - 1
		while _last_continuous_off_beat < target_off:
			_last_continuous_off_beat += 1
			var off_in_measure := posmod(_last_continuous_off_beat, active_track.beats_per_measure)
			off_beat.emit(_last_continuous_off_beat, off_in_measure)


func _reset_counters() -> void:
	song_time = 0.0
	song_beat = 0.0
	song_step = 0.0
	on_beat_phase = 0.0
	off_beat_phase = 0.0
	current_beat = -1
	current_step = -1
	current_measure = -1
	_prev_song_time = -INF
	_last_raw_playback_pos = 0.0
	_last_step = -1
	_last_beat = -1
	_last_measure = -1
	_last_continuous_off_beat = -1
	_last_count_in_beat = 0


func _handle_loop_wrap() -> void:
	loop_count += 1
	_reset_counters()
	track_looped.emit(loop_count)


func _on_audio_finished() -> void:
	if not is_running or is_paused or active_track == null:
		return
	if active_track.looping:
		_handle_loop_wrap()
		_player.play(0.0)
	else:
		stop_track()
