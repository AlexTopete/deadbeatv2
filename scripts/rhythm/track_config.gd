class_name TrackConfig
extends Resource

@export_group("Track Info")
@export var track_id: StringName = &""
@export var display_name: String = ""
@export var audio_stream: AudioStream
@export var looping: bool = true

@export_group("Timing")
@export_range(20.0, 300.0, 0.1) var bpm: float = 120.0
## Silencio antes del primer beat en segundos
@export var song_offset_sec: float = 0.0
@export_range(1, 16, 1) var beats_per_measure: int = 4
## Subdivisiones por beat: 1 = negras, 2 = corcheas, 3 = tresillos, 4 = semicorcheas
@export_range(1, 8, 1) var steps_per_beat: int = 4
## -1 = calculo automatico del contratiempo ( si steps_per_beat es par)
##para subdivisiones impares (x ejemplo: tresillos), usa un indice explícito en 1...(steps_per_beat - 1)
@export_range(-1, 7, 1) var off_beat_step_index: int = -1

@export_group("Action Grids")
## Mascaras opcionales por accion (0 = inactivo, otro de 0 = activo)
## La longitud suele ser beats_per_measure * steps_per_beat
##pero cualquier longitud envuelve de forma limpia con modulo
## Si una accion se omite o esta vacia usa la regla de pulso por defecto
@export var action_masks: Dictionary[StringName, PackedByteArray] = {}


func get_seconds_per_beat() -> float:
	if not is_finite(bpm) or bpm <= 0.0:
		push_error("TrackConfig '%s': invalid bpm (%s); defaulting to 120.0 BPM." % [track_id, bpm])
		return 0.5
	return 60.0 / bpm


func get_seconds_per_step() -> float:
	if steps_per_beat < 1:
		push_error("TrackConfig '%s': invalid steps_per_beat (%d); defaulting to 1." % [track_id, steps_per_beat])
		return get_seconds_per_beat()
	return get_seconds_per_beat() / float(steps_per_beat)


func get_steps_per_measure() -> int:
	return maxi(beats_per_measure, 1) * maxi(steps_per_beat, 1)


## Devuelve el indice de paso dentro de un beat (1..steps_per_beat-1) usado para
## ticks de off_beat (o -1 si no hay una mitad entera exacta)
@warning_ignore("integer_division")
func get_effective_off_beat_step() -> int:
	if steps_per_beat < 2:
		return -1
	if off_beat_step_index >= 1:
		return clampi(off_beat_step_index, 1, steps_per_beat - 1)
	if off_beat_step_index == -1 and steps_per_beat % 2 == 0:
		return steps_per_beat / 2
	return -1


func is_step_on_beat(step_index: int) -> bool:
	return step_index >= 0 and steps_per_beat >= 1 and posmod(step_index, steps_per_beat) == 0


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
	if not is_finite(bpm) or bpm <= 0.0:
		errors.append("bpm must be a finite value > 0.")
	if not is_finite(song_offset_sec):
		errors.append("song_offset_sec must be finite.")
	if steps_per_beat < 1:
		errors.append("steps_per_beat must be >= 1.")
	if beats_per_measure < 1:
		errors.append("beats_per_measure must be >= 1.")
	if off_beat_step_index < -1:
		if steps_per_beat < 2:
			errors.append("off_beat_step_index must be -1 when steps_per_beat < 2.")
		else:
			errors.append("off_beat_step_index must be -1 (auto) or in 1..%d." % (steps_per_beat - 1))
	elif off_beat_step_index == 0:
		errors.append("off_beat_step_index cannot be 0 (collides with on-beat).")
	elif off_beat_step_index >= steps_per_beat:
		errors.append(
			"off_beat_step_index (%d) must be < steps_per_beat (%d)."
			% [off_beat_step_index, steps_per_beat]
		)
	return errors
