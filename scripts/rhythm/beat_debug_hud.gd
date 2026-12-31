extends CanvasLayer

@export var test_track: TrackConfig
@export var auto_play: bool = true

var _info_label: Label
var _on_rect: ColorRect
var _off_rect: ColorRect
var _on_flash: float = 0.0
var _off_flash: float = 0.0
var _last_event: String = "-"


func _ready() -> void:
	_build_ui()
	BeatClock.on_beat.connect(_on_beat)
	BeatClock.off_beat.connect(_on_off_beat)
	BeatClock.measure_tick.connect(_on_measure)

	if auto_play and test_track != null:
		BeatClock.play_track(test_track)


func _exit_tree() -> void:
	if BeatClock.on_beat.is_connected(_on_beat):
		BeatClock.on_beat.disconnect(_on_beat)
	if BeatClock.off_beat.is_connected(_on_off_beat):
		BeatClock.off_beat.disconnect(_on_off_beat)
	if BeatClock.measure_tick.is_connected(_on_measure):
		BeatClock.measure_tick.disconnect(_on_measure)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_P:
			BeatClock.set_paused(not BeatClock.is_paused)
		KEY_BRACKETLEFT:
			BeatClock.set_user_latency_ms(BeatClock.user_latency_ms - 5.0)
		KEY_BRACKETRIGHT:
			BeatClock.set_user_latency_ms(BeatClock.user_latency_ms + 5.0)
		KEY_BACKSPACE:
			BeatClock.restart_track()


func _process(delta: float) -> void:
	_on_flash = maxf(0.0, _on_flash - delta * 6.0)
	_off_flash = maxf(0.0, _off_flash - delta * 6.0)

	_on_rect.color = Color(0.2, 0.2, 0.2).lerp(Color(0.2, 1.0, 0.4), _on_flash)
	_off_rect.color = Color(0.2, 0.2, 0.2).lerp(Color(1.0, 0.6, 0.1), _off_flash)

	var track_name := BeatClock.active_track.display_name if BeatClock.active_track else "None"
	_info_label.text = (
		"Track: %s | BPM: %.1f | Loop: %d | %s\n"
		+ "song_time: %.3fs | song_beat: %.2f | step: %d | beat: %d | measure: %d\n"
		+ "on_phase: %.2f | off_phase: %.2f | out_lat: %.1fms | user_lat: %.1fms\n"
		+ "Last event: %s   [P] Pause  [Backspace] Restart  [[ / ]] Latency ±5ms"
	) % [
		track_name,
		BeatClock.active_track.bpm if BeatClock.active_track else 0.0,
		BeatClock.loop_count,
		"PAUSED" if BeatClock.is_paused else ("PLAYING" if BeatClock.is_running else "STOPPED"),
		BeatClock.song_time,
		BeatClock.song_beat,
		BeatClock.current_step,
		BeatClock.current_beat,
		BeatClock.current_measure,
		BeatClock.on_beat_phase,
		BeatClock.off_beat_phase,
		BeatClock.get_output_latency_ms(),
		BeatClock.user_latency_ms,
		_last_event,
	]


func _on_beat(beat_index: int, beat_in_measure: int) -> void:
	_on_flash = 1.0
	_last_event = "ON_BEAT %d (bar %d)" % [beat_index, beat_in_measure + 1]


func _on_off_beat(beat_index: int, beat_in_measure: int) -> void:
	_off_flash = 1.0
	_last_event = "OFF_BEAT %d (bar %d)" % [beat_index, beat_in_measure + 1]


func _on_measure(measure_index: int) -> void:
	_last_event = "MEASURE %d" % [measure_index + 1]


func _build_ui() -> void:
	var panel := VBoxContainer.new()
	panel.position = Vector2(16, 16)
	add_child(panel)

	_info_label = Label.new()
	panel.add_child(_info_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	_on_rect = ColorRect.new()
	_on_rect.custom_minimum_size = Vector2(64, 64)
	row.add_child(_on_rect)

	_off_rect = ColorRect.new()
	_off_rect.custom_minimum_size = Vector2(64, 64)
	row.add_child(_off_rect)
