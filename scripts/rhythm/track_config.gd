class_name TrackConfig
extends Resource

@export_group("Track Info")
@export var track_id: StringName = &""
@export var display_name: String = ""
@export var audio_stream: AudioStream
@export var looping: bool = true

@export_group("Timing")
@export_range(20.0, 300.0, 0.1) var bpm: float = 120.0
## silencio antes del primer beat en segundos
@export var song_offset_sec: float = 0.0
@export_range(1, 16, 1) var beats_per_measure: int = 4
## subdivisiones por beat: 1 = negras, 2 = corcheas, 3 = tresillos, 4 = semicorcheas.
@export_range(1, 8, 1) var steps_per_beat: int = 4
## si lo dejas en -1 se hace automatico el beat / offbeat (solo si steps_per_beat es UN NUMERO PAR).
## poner explicitamente en (0 .. steps_per_beat - 1) para sub divisiones impar como tresillos. 
@export var off_beat_step_index: int = -1

@export_group("Hit Windows (ms)")
## ventans simetricas (+/- ms sobre el grid exacto).
@export_range(5.0, 150.0, 1.0) var perfect_window_ms: float = 50.0
@export_range(10.0, 250.0, 1.0) var good_window_ms: float = 105.0

@export_group("Action Grids")
## Optional per-action step masks (0 = inactive, non-zero = active).
## Length is typically beats_per_measure * steps_per_beat (e.g., 16 for 4/4 in 16ths),
## but any length wraps cleanly via modulo.
## Leave an action omitted/empty to fall back to the default pulse rule.
@export var action_masks: Dictionary[StringName, PackedByteArray] = {}


func get_seconds_per_beat() -> float:
	return 60.0 / bpm


func get_seconds_per_step() -> float:
	return get_seconds_per_beat() / float(steps_per_beat)


func get_steps_per_measure() -> int:
	return beats_per_measure * steps_per_beat


## Returns the step index within a single beat (0..steps_per_beat-1) used for
## discrete off-beat ticks, or -1 if the subdivision has no exact integer half-beat.
@warning_ignore("integer_division")
func get_effective_off_beat_step() -> int:
	if off_beat_step_index >= 0:
		return clampi(off_beat_step_index, 0, steps_per_beat - 1)
	if steps_per_beat % 2 == 0:
		return steps_per_beat / 2
	return -1


func is_step_on_beat(step_index: int) -> bool:
	return step_index >= 0 and posmod(step_index, steps_per_beat) == 0


func is_step_off_beat(step_index: int) -> bool:
	var off_step := get_effective_off_beat_step()
	return step_index >= 0 and off_step >= 0 and posmod(step_index, steps_per_beat) == off_step


func is_step_active_for_action(
	step_index: int,
	action_id: StringName,
	default_pulse: RhythmTypes.PulseKind = RhythmTypes.PulseKind.ON_BEAT
) -> bool:
	if step_index < 0:
		return false

	if action_masks.has(action_id):
		var mask: PackedByteArray = action_masks[action_id]
		if not mask.is_empty():
			return mask[posmod(step_index, mask.size())] != 0

	match default_pulse:
		RhythmTypes.PulseKind.ON_BEAT:
			return is_step_on_beat(step_index)
		RhythmTypes.PulseKind.OFF_BEAT:
			return is_step_off_beat(step_index)
		RhythmTypes.PulseKind.BOTH_PULSES:
			return is_step_on_beat(step_index) or is_step_off_beat(step_index)
		RhythmTypes.PulseKind.ANY_STEP:
			return true
	return false


func get_validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if audio_stream == null:
		errors.append("audio_stream is not assigned.")
	if bpm <= 0.0:
		errors.append("bpm must be > 0.")
	if steps_per_beat < 1:
		errors.append("steps_per_beat must be >= 1.")
	if beats_per_measure < 1:
		errors.append("beats_per_measure must be >= 1.")
	if good_window_ms < perfect_window_ms:
		errors.append("good_window_ms should be >= perfect_window_ms.")
	if off_beat_step_index >= steps_per_beat:
		errors.append("off_beat_step_index must be < steps_per_beat.")
	return errors
