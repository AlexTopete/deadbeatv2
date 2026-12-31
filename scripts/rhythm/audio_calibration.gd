class_name AudioCalibration
extends RefCounted

const SETTINGS_PATH := "user://settings.cfg"
const SECTION_AUDIO := "audio"
const KEY_USER_LATENCY_MS := "user_latency_ms"
const MIN_LATENCY_MS := -300.0
const MAX_LATENCY_MS := 500.0


static func load_user_latency_ms() -> float:
	var cfg := ConfigFile.new()
	var err := cfg.load(SETTINGS_PATH)
	if err != OK:
		return 0.0
	var value: float = cfg.get_value(SECTION_AUDIO, KEY_USER_LATENCY_MS, 0.0)
	return clampf(value, MIN_LATENCY_MS, MAX_LATENCY_MS)


static func save_user_latency_ms(latency_ms: float) -> Error:
	var cfg := ConfigFile.new()
	# Load existing file first so we don't wipe unrelated future settings.
	cfg.load(SETTINGS_PATH)
	cfg.set_value(
		SECTION_AUDIO,
		KEY_USER_LATENCY_MS,
		clampf(latency_ms, MIN_LATENCY_MS, MAX_LATENCY_MS)
	)
	return cfg.save(SETTINGS_PATH)
