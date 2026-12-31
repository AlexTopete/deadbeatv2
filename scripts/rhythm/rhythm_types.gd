class_name RhythmTypes
extends RefCounted

enum Judgment {
	MISS,
	GOOD,
	PERFECT,
}

enum PulseKind {
	ON_BEAT,
	OFF_BEAT,
	BOTH_PULSES,
	ANY_STEP,
}

# IDs para las acciones 
const ACTION_SHOOT: StringName = &"shoot"
const ACTION_RELOAD: StringName = &"reload"
const ACTION_PUMP: StringName = &"pump"
const ACTION_DASH: StringName = &"dash"
const ACTION_JUMP: StringName = &"jump"


class TimingResult extends RefCounted:
	var judgment: Judgment = Judgment.MISS
	## error en milisegundos : negativo = early, positivo = late
	var delta_ms: float = 0.0
	var target_step: int = -1
	var target_beat: float = -1.0
	var action_id: StringName = &""
	var is_late: bool = false

	static func make(
		p_judgment: Judgment,
		p_delta_ms: float,
		p_target_step: int,
		p_target_beat: float,
		p_action_id: StringName
	) -> TimingResult:
		var r := TimingResult.new()
		r.judgment = p_judgment
		r.delta_ms = p_delta_ms
		r.target_step = p_target_step
		r.target_beat = p_target_beat
		r.action_id = p_action_id
		r.is_late = p_delta_ms > 0.0
		return r

	func is_hit() -> bool:
		return judgment != Judgment.MISS


class QueuedAction extends RefCounted:
	var action_id: StringName = &""
	var result: TimingResult
	var enqueued_song_time: float = 0.0
	var payload: Dictionary = {}

	static func make(
		p_action_id: StringName,
		p_result: TimingResult,
		p_song_time: float,
		p_payload: Dictionary = {}
	) -> QueuedAction:
		var q := QueuedAction.new()
		q.action_id = p_action_id
		q.result = p_result
		q.enqueued_song_time = p_song_time
		q.payload = p_payload
		return q
