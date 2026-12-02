extends RefCounted
## The vertical checks of #168 (ADR 0016 Amendment 2, tests 2, 3 and 7), fed with the observer of
## the #35 rig after every step. The pitch rate cap itself sits in the shared smoothness checker
## (Rig.Smooth, "pitch_rate"). Test helper only.
##
## - "vert_accel": the vertical acceleration from FishSwimState.velocity outside recovery (and not
##   in the step after it) is at most accel_max x sin(pitch limit) + max(speed before, after) x
##   pitch_rate_max. The kinematic bound: "<= accel_max" alone is not a #35 property.
## - "lift": the vertical speed is at most max(speed x sin(travel pitch), 0), the pitch being the
##   one before or after the step (the velocity is the displacement): items never lift.
## - "bobbing": at most 2 sign flips of the travel pitch rate (above 5 percent of the pitch rate
##   cap) within 1 s.

const Rig := preload("res://tests/helpers/fish_swim_rig.gd")

const EPS: float = 1e-6
## The vertical speed is the displacement of a step and the speed and pitch are read after it: that
## differs by a few 1e-6 m/s on the #35 steering itself (no-item control), a lift is millimetres.
const LIFT_EPS: float = 1e-5
const WINDOW_S: float = 1.0
const FLIPS_MAX: int = 2
const DEADBAND: float = 0.05
const MAX_SAMPLES: int = 12


## The checker of the members of one setup.
class Vertical:
	extends RefCounted
	var violations: Dictionary[String, int] = {}
	var samples: PackedStringArray = PackedStringArray()
	## The most sign flips of the pitch rate within one second, per fish.
	var worst_flips: PackedInt32Array = PackedInt32Array()
	## The largest vertical acceleration seen (m/s^2) and the largest share of its bound.
	var max_accel: float = 0.0
	var max_accel_share: float = 0.0
	## The largest excess of the vertical speed over max(speed x sin(travel pitch), 0).
	var max_lift: float = 0.0
	var _members: Array[Rig.Member] = []
	var _has_prev: bool = false
	var _prev_vy: PackedFloat64Array = PackedFloat64Array()
	var _prev_speed: PackedFloat64Array = PackedFloat64Array()
	var _prev_rec: PackedByteArray = PackedByteArray()
	var _prev_travel: PackedFloat64Array = PackedFloat64Array()
	var _last_sign: PackedInt32Array = PackedInt32Array()
	var _flips: Array[PackedFloat64Array] = []

	func _init(members: Array[Rig.Member]) -> void:
		_members = members
		_last_sign.resize(members.size())
		worst_flips.resize(members.size())
		for _index: int in members.size():
			_flips.append(PackedFloat64Array())

	func total() -> int:
		var sum: int = 0
		for key: String in violations:
			sum += violations[key]
		return sum

	func report() -> String:
		return "%s %s" % [violations, samples]

	func _flag(kind: String, member: Rig.Member, time: float, detail: String) -> void:
		violations[kind] = violations.get(kind, 0) + 1
		if samples.size() < MAX_SAMPLES:
			samples.append("%s %s t=%.3f %s" % [kind, member.uid, time, detail])

	## Checks the observer values of one step of `delta` seconds ending at `time`.
	func check(obs: Rig.Observer, time: float, delta: float) -> void:
		for index: int in _members.size():
			_check_fish(obs, index, time, delta)
		_prev_vy.resize(_members.size())
		_prev_speed.resize(_members.size())
		_prev_rec.resize(_members.size())
		_prev_travel.resize(_members.size())
		for index: int in _members.size():
			_prev_vy[index] = obs.velocity[index].y
			_prev_speed[index] = obs.speed[index]
			_prev_rec[index] = obs.recovering[index]
			_prev_travel[index] = obs.travel_pitch[index]
		_has_prev = true

	func _check_fish(obs: Rig.Observer, index: int, time: float, delta: float) -> void:
		var member: Rig.Member = _members[index]
		var recovering: bool = obs.recovering[index] == 1
		if not _has_prev:
			return
		if not recovering:
			# The velocity is the displacement of the step and the observed pitch is the one after
			# it, so the pitch before the step counts as well.
			var rising: float = maxf(
				obs.speed[index] * maxf(sin(obs.travel_pitch[index]), sin(_prev_travel[index])), 0.0
			)
			max_lift = maxf(max_lift, obs.velocity[index].y - rising)
			if obs.velocity[index].y > rising + LIFT_EPS:
				_flag(
					"lift",
					member,
					time,
					"vy %.7f, along the travel direction %.7f" % [obs.velocity[index].y, rising]
				)
		if not recovering and _prev_rec[index] == 0:
			var accel: float = absf(obs.velocity[index].y - _prev_vy[index]) / delta
			var bound: float = (
				member.accel_cap * sin(member.pitch_cap)
				+ maxf(_prev_speed[index], obs.speed[index]) * member.pitch_rate_cap
				+ EPS
			)
			max_accel = maxf(max_accel, accel)
			max_accel_share = maxf(max_accel_share, accel / bound)
			if accel > bound:
				_flag("vert_accel", member, time, "%.4f m/s2, bound %.4f" % [accel, bound])
		_count_flips(index, member, (obs.travel_pitch[index] - _prev_travel[index]) / delta, time)

	func _count_flips(index: int, member: Rig.Member, rate: float, time: float) -> void:
		if absf(rate) <= member.pitch_rate_cap * DEADBAND:
			return
		var sign_now: int = 1 if rate > 0.0 else -1
		var last: int = _last_sign[index]
		_last_sign[index] = sign_now
		if last == 0 or last == sign_now:
			return
		var times: PackedFloat64Array = _flips[index]
		times.append(time)
		while times.size() > 0 and times[0] < time - WINDOW_S:
			times.remove_at(0)
		_flips[index] = times
		worst_flips[index] = maxi(worst_flips[index], times.size())
		if times.size() > FLIPS_MAX:
			_flag("bobbing", member, time, "%d pitch rate sign flips within 1 s" % times.size())
