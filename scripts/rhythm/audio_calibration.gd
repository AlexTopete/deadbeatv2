class_name AudioCalibration
extends RefCounted

const SETTINGS_PATH := "user://settings.cfg"
const SECTION_AUDIO := "audio"
const KEY_USER_LATENCY_MS := "user_latency_ms"
const SECTION_VIDEO := "video"
const KEY_VISUAL_LATENCY_MS := "visual_latency_ms"
const MIN_LATENCY_MS := -300.0
const MAX_LATENCY_MS := 500.0


## Latencia de audio del usuario en ms (valores + retrasan la rejilla para audífonos Bluetooth, etc.).
static func load_user_latency_ms() -> float:
	return _load_latency_ms(SECTION_AUDIO, KEY_USER_LATENCY_MS)


static func save_user_latency_ms(latency_ms: float) -> Error:
	return _save_latency_ms(SECTION_AUDIO, KEY_USER_LATENCY_MS, latency_ms)


## Latencia visual del usuario en ms (monitor/V-Sync); solo afecta fases visuales y shaders.
static func load_visual_latency_ms() -> float:
	return _load_latency_ms(SECTION_VIDEO, KEY_VISUAL_LATENCY_MS)


static func save_visual_latency_ms(latency_ms: float) -> Error:
	return _save_latency_ms(SECTION_VIDEO, KEY_VISUAL_LATENCY_MS, latency_ms)


static func _load_latency_ms(section: String, key: String) -> float:
	var cfg := ConfigFile.new()
	var err := cfg.load(SETTINGS_PATH)
	if err == ERR_FILE_NOT_FOUND:
		return 0.0
	if err != OK:
		push_warning(
			"AudioCalibration: could not load '%s' (err %d); using 0.0 ms."
			% [SETTINGS_PATH, err]
		)
		return 0.0

	var raw: Variant = cfg.get_value(section, key, 0.0)
	if typeof(raw) != TYPE_FLOAT and typeof(raw) != TYPE_INT:
		push_warning(
			"AudioCalibration: invalid value type for [%s]/%s; using 0.0 ms."
			% [section, key]
		)
		return 0.0

	var value := float(raw)
	if not is_finite(value):
		push_warning(
			"AudioCalibration: non-finite value for [%s]/%s; using 0.0 ms."
			% [section, key]
		)
		return 0.0

	return clampf(value, MIN_LATENCY_MS, MAX_LATENCY_MS)


static func _save_latency_ms(section: String, key: String, latency_ms: float) -> Error:
	var cfg := ConfigFile.new()
	# Cargar primero para no borrar futuros ajustes en otras secciones.
	var load_err := cfg.load(SETTINGS_PATH)
	if load_err != OK and load_err != ERR_FILE_NOT_FOUND:
		push_warning(
			"AudioCalibration: existing '%s' could not be loaded (err %d); recreating [%s]/%s."
			% [SETTINGS_PATH, load_err, section, key]
		)

	var safe_value := 0.0
	if is_finite(latency_ms):
		safe_value = clampf(latency_ms, MIN_LATENCY_MS, MAX_LATENCY_MS)
	else:
		push_warning(
			"AudioCalibration: attempted to save non-finite latency for [%s]/%s; storing 0.0 ms."
			% [section, key]
		)

	cfg.set_value(section, key, safe_value)
	return cfg.save(SETTINGS_PATH)
