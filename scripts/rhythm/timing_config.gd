class_name TimingConfig
extends Resource

## Ventanas en milisegundos (mitad simetrica +/- alrededor del pulso exacto
## no puedan alterarse desde archivos 
@export_group("Hit Windows (ms)")
@export_range(5.0, 150.0, 1.0) var perfect_window_ms: float = 50.0
@export_range(10.0, 250.0, 1.0) var good_window_ms: float = 105.0


func get_validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if not is_finite(perfect_window_ms) or perfect_window_ms <= 0.0:
		errors.append("perfect_window_ms must be a finite value > 0.")
	if not is_finite(good_window_ms) or good_window_ms <= 0.0:
		errors.append("good_window_ms must be a finite value > 0.")
	if (
		is_finite(perfect_window_ms)
		and is_finite(good_window_ms)
		and good_window_ms < perfect_window_ms
	):
		errors.append("good_window_ms must be >= perfect_window_ms.")
	return errors


## Avisa si good_window_ms alcanza o supera medio beat para un BPM dado
## (en ese caso, las ventanas de beats consecutivos se tocan o solapan).
func get_warnings_for_bpm(bpm: float) -> PackedStringArray:
	var warnings := PackedStringArray()
	if not is_finite(bpm) or bpm <= 0.0:
		warnings.append("Cannot check hit windows against invalid BPM (%s)." % bpm)
		return warnings

	var half_beat_ms := (60000.0 / bpm) * 0.5
	if good_window_ms >= half_beat_ms:
		warnings.append(
			"good_window_ms (%.1f ms) >= half-beat (%.1f ms at %.1f BPM); adjacent windows may overlap."
			% [good_window_ms, half_beat_ms, bpm]
		)
	return warnings
