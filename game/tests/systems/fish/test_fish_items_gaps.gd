extends GdUnitTestSuite
## #168 narrow gaps and the stuck rule with items (owner: developer; BA decisions Q2, Q17 of #35,
## round 2 item 2, round 3 item 1; ADR 0016): a fish passes a gap between two items only when the
## gap is at least 2 x its horizontal avoidance radius (0.6 x adult length at the default ratio) and
## otherwise turns back without getting stuck; a fish pressed into a gap that is too narrow (walk-in
## and placed-on drivers) ends in free water within 10 s; a pinned or paused fish never triggers the
## stuck rule; touching footprints are one shape (no pocket trap). The channel geometry is that of
## the acceptance criteria: two 28 x 7 cm water-line boxes side by side, long edges along x, the
## fish on the axis 30 cm before the mouth, the target 30 cm beyond the far end, 30 s. Test
## decisions: the gaps are derived from the shipped tuning (0.8 x and 1.25 x the need) and, at the
## default ratios, also fixed in centimetres; the start and the target are kept inside the glass
## limit of the species (the angelfish radius leaves less than 30 cm); "free water" is a plan
## distance of at least 0.9 x the radius from every box (a soft target, 10 percent tolerance) and
## the hard glass limit; the hop or target the stuck rule picks is not readable from outside, so the
## tests assert the outcome (never in the gap, free water, not slow for more than 6 s), as the
## technical plan says. The step variants run the derived gaps at 1/30, 1/60 and 1/144 s.

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const FishApi := preload("res://tests/helpers/fish_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const Factory := preload("res://tests/helpers/factory.gd")

const SLOW_STEP := 1.0 / 30.0
const FAST_STEP := 1.0 / 144.0
const RUN_S := 30.0
const TURN_BACK_S := 60.0
const NEAR := 0.95
const FREE_S := 10.0
const WALK_IN_S := 30.0
const GLASS_GAP := 0.02
const FREE_TOLERANCE := 0.9
const NARROW := 0.8
const WIDE := 1.25
const POCKET_S := 60.0
## Fixed gaps in cm and who passes at the default ratios; the columns are the species in the order
## neon tetra, bronze corydoras, angelfish (looked up by COLUMN, never by FishApi.IDS order).
## The needs at the default ratios (BA decision after the owner playtest of #172).
const NEEDS_M: Dictionary[StringName, float] = {
	FishApi.NEON: 0.015,
	FishApi.CORY: 0.0275,
	FishApi.ANGEL: 0.0432,
}
const AMPHORA_HALF_LENGTH_M := 0.045
const MEDIUM: StringName = &"tank_medium_1"
const CRUISE_START_X := 0.2
const CRUISE_SETTLE_S := 30.0
const CRUISE_S := 180.0
const CRUISE_HALF_M := 0.1
const COLUMN: Dictionary[StringName, int] = {
	FishApi.NEON: 1,
	FishApi.CORY: 2,
	FishApi.ANGEL: 3,
}
const TABLE: Array[Array] = [
	[1.2, false, false, false],
	[2.0, true, false, false],
	[3.45, true, true, false],
	[5.4, true, true, true],
]


func _available() -> bool:
	assert_bool(ItemApi.available()).override_failure_message(ItemApi.missing_message()).is_true()
	return ItemApi.available()


func _half_length() -> float:
	return ItemRig.footprint_cm(ItemRig.BRANCH).x / 200.0


## The start and the target x of a species: 30 cm before the mouth and beyond the far end, inside
## the glass limit.
func _ends(setup: Rig.Setup, half_length: float = -1.0) -> Vector2:
	var limit: float = 0.5 - float(setup.members[0].extents.get("horizontal_radius_m")) - GLASS_GAP
	var reach: float = (_half_length() if half_length < 0.0 else half_length) + ItemRig.GAP_FAR_M
	return Vector2(-minf(reach, limit), minf(reach, limit))


func _gap_problem(setup: Rig.Setup, boxes: Array[ItemRig.Box], gap: float) -> String:
	var member: Rig.Member = setup.members[0]
	# A fish that passes the gap needs no route round the slabs; only a fish that turns back does.
	var route: String = ""
	if gap < ItemRig.need(member):
		route = ItemRig.route_problem(setup, member, gap)
	return route if not route.is_empty() else _fixture_problem(setup, boxes)


func _fixture_problem(setup: Rig.Setup, boxes: Array[ItemRig.Box]) -> String:
	for box: ItemRig.Box in boxes:
		var problem: String = ItemRig.tall_problem(setup, setup.members[0], box, 0.0, 0.0)
		if not problem.is_empty():
			return problem
	return ""


## One channel run of a species through a gap of `gap` metres: {"track", "boxes", "member",
## "far", "target", "setup"}; empty when a class is missing.
func _channel(id: StringName, gap: float, step: float, seconds: float = RUN_S) -> Dictionary:
	var probe: Rig.Setup = ItemRig.open_one(id, 0.0, 0.0)
	if probe == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return {}
	var ends: Vector2 = _ends(probe)
	var setup: Rig.Setup = ItemRig.open_one(id, ends.x, 0.0)
	var boxes: Array[ItemRig.Box] = ItemRig.channel(gap, setup.water_line)
	var problem: String = _gap_problem(setup, boxes, gap)
	assert_str(problem).override_failure_message("fixture: " + problem).is_empty()
	ItemRig.apply(setup, boxes)
	var member: Rig.Member = setup.members[0]
	var target: Vector3 = Vector3(ends.y, ItemRig.height_in_band(setup, member, ends.y, 0.0), 0.0)
	var track: ItemRig.Track = ItemRig.follow(setup, target, seconds, step)
	return {
		"track": track,
		"boxes": boxes,
		"member": member,
		"far": _half_length(),
		"target": target,
		"setup": setup,
	}


func _check_common(run: Dictionary, label: String) -> void:
	var track: ItemRig.Track = run["track"]
	var boxes: Array[ItemRig.Box] = run["boxes"]
	(
		assert_float(ItemRig.inside_run(track, boxes))
		. override_failure_message(label + ": the centre was inside a box")
		. is_less_equal(0.0)
	)
	(
		assert_int(track.smooth.total())
		. override_failure_message("%s: a cap broke: %s" % [label, track.smooth.report()])
		. is_equal(0)
	)
	assert_int(track.limits.total()).override_failure_message(track.limits.report()).is_equal(0)
	var clip: String = ItemRig.clip_problem(track, boxes)
	assert_str(clip).override_failure_message("%s: %s" % [label, clip]).is_empty()


## Never over: no entry onto the footprint of an item the species may not pass over (the item
## reaches into its band), from outside and outside the recovery ease.
func _expect_never_over(run: Dictionary, label: String) -> void:
	var setup: Rig.Setup = run["setup"]
	var member: Rig.Member = run["member"]
	var overs: ItemRig.Overs = ItemRig.over_entries(
		run["track"], run["boxes"], ItemRig.blocked_uids(setup, member)
	)
	(
		assert_int(overs.entries)
		. override_failure_message(
			"%s: swam over an item it cannot pass: %s" % [label, overs.report()]
		)
		. is_equal(0)
	)


func _expect_pass(run: Dictionary, gap: float, label: String) -> void:
	if run.is_empty():
		return
	_check_common(run, label)
	var track: ItemRig.Track = run["track"]
	var far: float = float(run["far"])
	(
		assert_float(ItemRig.reached_x(track, far))
		. override_failure_message("%s: should have passed the gap within %.0f s" % [label, RUN_S])
		. is_greater_equal(0.0)
	)
	(
		assert_bool(
			ItemRig.entered_gap(track, -far, far, gap / 2.0, float(run.get("gap_top", INF)))
		)
		. override_failure_message("%s: the fish did not go through the gap" % label)
		. is_true()
	)


## Turns back: never in the channel, goes round the boxes to the far side outside the channel and
## arrives at the override target within 60 s, calm (BA decision after code review round 1).
func _expect_turn_back(run: Dictionary, gap: float, label: String) -> void:
	if run.is_empty():
		return
	_check_common(run, label)
	_expect_never_over(run, label)
	var track: ItemRig.Track = run["track"]
	var far: float = float(run["far"])
	var member: Rig.Member = run["member"]
	var target: Vector3 = run["target"]
	(
		assert_bool(
			ItemRig.entered_gap(track, -far, far, gap / 2.0, float(run.get("gap_top", INF)))
		)
		. override_failure_message("%s: the fish entered the gap of %.1f cm" % [label, gap * 100.0])
		. is_false()
	)
	(
		assert_int(int(track.smooth.violations.get("flips", 0)))
		. override_failure_message("%s: the fish circles at the mouth (heading flips)" % label)
		. is_equal(0)
	)
	var reached: float = ItemRig.reached_x(track, far)
	(
		assert_float(reached)
		. override_failure_message("%s: the fish never went round to the far side in 60 s" % label)
		. is_greater_equal(0.0)
	)
	var arrival: float = ItemApi.tuning_number(Api.tuning(), "detour_radius_bl") * member.length_m
	var arrived: int = ItemRig.arrival_index(track, target, arrival)
	(
		assert_float(ItemRig.slow_streak(track, arrived))
		. override_failure_message("%s: slow for too long before arriving, it is stuck" % label)
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)
	var nearest: float = INF
	for point: Vector3 in track.pos:
		nearest = minf(nearest, Vector2(point.x - target.x, point.z - target.z).length())
	(
		assert_float(nearest)
		. override_failure_message("%s: never got within %.3f m of the target" % [label, arrival])
		. is_less_equal(arrival)
	)


func _derived(step: float) -> void:
	if not _available():
		return
	for id: StringName in FishApi.IDS:
		var member: Rig.Member = Rig.member_of(id, Rig.uids(1)[0])
		if member == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var need: float = ItemRig.need(member)
		assert_float(need).override_failure_message("the item radius ratio is missing").is_greater(
			0.0
		)
		if need <= 0.0:
			return
		var tag: String = "%s at 1/%d" % [id, roundi(1.0 / step)]
		_expect_turn_back(
			_channel(id, need * NARROW, step, TURN_BACK_S), need * NARROW, "0.8 x need, " + tag
		)
		_expect_pass(_channel(id, need * WIDE, step), need * WIDE, "1.25 x need, " + tag)


func test_168_a_gap_under_the_need_turns_back_and_a_wider_one_passes_at_1_60() -> void:
	_derived(Rig.STEP)


func test_168_a_gap_under_the_need_turns_back_and_a_wider_one_passes_at_1_30() -> void:
	_derived(SLOW_STEP)


func test_168_a_gap_under_the_need_turns_back_and_a_wider_one_passes_at_1_144() -> void:
	_derived(FAST_STEP)


func test_168_the_need_is_two_horizontal_radii_of_the_adult_length_per_species() -> void:
	for id: StringName in FishApi.IDS:
		var member: Rig.Member = Rig.member_of(id, Rig.uids(1)[0])
		if member == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var ratio: float = ItemApi.horizontal_ratio(Api.tuning(), id)
		(
			assert_float(ItemRig.need(member))
			. override_failure_message("%s: need is 2 x ratio x adult length" % id)
			. is_equal_approx(2.0 * ratio * member.length_m, 1e-9)
		)
		(
			assert_float(ItemRig.need(member))
			. override_failure_message("%s: need at the default ratios, in metres" % id)
			. is_equal_approx(NEEDS_M[id], 1e-9)
		)


func test_168_at_the_default_ratios_the_gaps_of_1_5_2_5_5_and_9_cm_let_the_right_species_through(
) -> void:
	if not _available():
		return
	for row: Array in TABLE:
		var gap: float = float(row[0]) / 100.0
		for id: StringName in FishApi.IDS:
			var passes: bool = bool(row[COLUMN[id]])
			var run: Dictionary = _channel(id, gap, Rig.STEP, RUN_S if passes else TURN_BACK_S)
			var label: String = "%s, gap %.1f cm" % [id, float(row[0])]
			if passes:
				_expect_pass(run, gap, label)
			else:
				_expect_turn_back(run, gap, label)


func _arrival_of(track: ItemRig.Track, target: Vector3, member: Rig.Member) -> int:
	var arrival: float = ItemApi.tuning_number(Api.tuning(), "detour_radius_bl") * member.length_m
	return ItemRig.arrival_index(track, target, arrival)


func _free_ok(point: Vector3, boxes: Array[ItemRig.Box], member: Rig.Member) -> bool:
	return ItemRig.free_distance(point, boxes) >= ItemRig.radius_h(member) * FREE_TOLERANCE


func _expect_free_water(run: Dictionary, label: String) -> void:
	var track: ItemRig.Track = run["track"]
	var boxes: Array[ItemRig.Box] = run["boxes"]
	var member: Rig.Member = run["member"]
	var at_ten: Vector3 = track.pos[roundi(FREE_S / track.step)]
	(
		assert_bool(_free_ok(at_ten, boxes, member))
		. override_failure_message("%s: not in free water at 10 s, at %s" % [label, at_ten])
		. is_true()
	)
	(
		assert_bool(_free_ok(track.last(), boxes, member))
		. override_failure_message(
			"%s: not in free water at the end, at %s" % [label, track.last()]
		)
		. is_true()
	)
	(
		assert_float(ItemRig.slow_streak(track))
		. override_failure_message("%s: slow for more than 6 s" % label)
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)


func test_168_walk_in_a_fish_sent_into_a_gap_of_0_8_x_the_need_ends_in_free_water_within_10_s(
) -> void:
	if not _available():
		return
	for id: StringName in FishApi.IDS:
		var probe: Rig.Setup = ItemRig.open_one(id, 0.0, 0.0)
		if probe == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var member: Rig.Member = probe.members[0]
		var gap: float = ItemRig.need(member) * NARROW
		var ends: Vector2 = _ends(probe)
		var setup: Rig.Setup = ItemRig.open_one(id, ends.x, 0.0)
		var boxes: Array[ItemRig.Box] = ItemRig.channel(gap, setup.water_line)
		var problem: String = _gap_problem(setup, boxes, gap)
		assert_str(problem).override_failure_message("fixture: " + problem).is_empty()
		ItemRig.apply(setup, boxes)
		var middle: Vector3 = Vector3(0.0, ItemRig.height_in_band(setup, member, 0.0, 0.0), 0.0)
		var track: ItemRig.Track = ItemRig.follow(setup, middle, WALK_IN_S)
		var run: Dictionary = {
			"track": track, "boxes": boxes, "member": member, "far": _half_length()
		}
		_check_common(run, "walk-in " + str(id))
		_expect_free_water(run, "walk-in " + str(id))
		(
			assert_bool(ItemRig.entered_gap(track, -_half_length(), _half_length(), gap / 2.0))
			. override_failure_message("walk-in %s: the centre was in the gap" % id)
			. is_false()
		)


func test_168_placed_on_a_hovering_fish_with_a_second_item_beside_it_ends_in_free_water_within_10_s(
) -> void:
	if not _available():
		return
	for id: StringName in FishApi.IDS:
		var setup: Rig.Setup = ItemRig.open_one(id, 0.0, 0.0, 0.5, Rig.LARGE, 0.0)
		if setup == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var member: Rig.Member = setup.members[0]
		var gap: float = ItemRig.need(member) * NARROW
		var boxes: Array[ItemRig.Box] = ItemRig.channel(gap, setup.water_line)
		var problem: String = _gap_problem(setup, boxes, gap)
		assert_str(problem).override_failure_message("fixture: " + problem).is_empty()
		var first: Array[ItemRig.Box] = [boxes[0]]
		ItemRig.apply(setup, first)
		var at_before: Vector3 = Rig.state_of(setup, member.uid).get("position")
		ItemRig.apply(setup, boxes)
		var at_after: Vector3 = Rig.state_of(setup, member.uid).get("position")
		(
			assert_float(at_before.distance_to(at_after))
			. override_failure_message("%s: committing the second item moved the fish at once" % id)
			. is_less(1e-6)
		)
		var track: ItemRig.Track = ItemRig.record(setup, WALK_IN_S)
		var run: Dictionary = {
			"track": track, "boxes": boxes, "member": member, "far": _half_length()
		}
		_check_common(run, "placed-on " + str(id))
		_expect_free_water(run, "placed-on " + str(id))


func test_168_a_paused_fish_next_to_an_item_never_triggers_the_stuck_rule() -> void:
	if not _available():
		return
	var setup: Rig.Setup = ItemRig.open_one(FishApi.CORY, -0.1, 0.0)
	if setup == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return
	var member: Rig.Member = setup.members[0]
	var box: ItemRig.Box = ItemRig.water_box(
		"b5000001", ItemRig.STONE, 0.0, 0.0, 0.0, setup.water_line
	)
	ItemRig.apply(setup, [box])
	setup.sim.call("set_override", member.uid, Vector3(0.2, 0.05, 0.0))
	setup.sim.call("set_paused", true)
	for _index: int in roundi(15.0 / Rig.STEP):
		setup.sim.call("step", Rig.STEP)
		var state: Object = Rig.state_of(setup, member.uid)
		assert_float(Api.number(state, "low_speed_time")).is_equal(0.0)
		assert_bool(Api.flag(state, "intends_to_move")).is_false()


func test_168_a_pinned_fish_next_to_an_item_never_triggers_the_stuck_rule() -> void:
	if not _available():
		return
	var uid: String = Rig.uids(1)[0]
	var setup: Rig.Setup = Rig.open(Rig.SMALL, [Rig.pinned_entry(uid)])
	if setup == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return
	var state: Object = Rig.state_of(setup, uid)
	assert_bool(Api.flag(state, "pinned")).override_failure_message("fixture: not pinned").is_true()
	var at: Vector3 = Api.vector(state, "position")
	var box: ItemRig.Box = ItemRig.water_box(
		"b5000002", ItemRig.AMPHORA, at.x + 0.12, at.z, 0.0, setup.water_line
	)
	ItemRig.apply(setup, [box])
	for _index: int in roundi(20.0 / Rig.STEP):
		setup.sim.call("step", Rig.STEP)
		state = Rig.state_of(setup, uid)
		assert_float(Api.number(state, "low_speed_time")).is_equal(0.0)
		assert_bool(Api.flag(state, "intends_to_move")).is_false()
		assert_bool(Api.flag(state, "pinned")).is_true()


func test_168_a_wall_of_touching_boxes_on_the_glass_is_one_shape_and_the_fish_swim_round_it(
) -> void:
	if not _available():
		return
	for id: StringName in [FishApi.NEON, FishApi.CORY]:
		var probe: Rig.Setup = ItemRig.open_one(id, 0.0, 0.0)
		if probe == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var line_z: float = -0.11
		var setup: Rig.Setup = ItemRig.open_one(id, -0.25, line_z)
		var water: float = setup.water_line
		var wall: Array[ItemRig.Box] = [
			ItemRig.slab("b6000001", Vector2(-0.02, -0.20), Vector2(0.02, -0.14), water),
			ItemRig.slab("b6000002", Vector2(-0.02, -0.14), Vector2(0.02, -0.08), water),
			ItemRig.slab("b6000003", Vector2(-0.02, -0.08), Vector2(0.02, -0.02), water),
		]
		var problem: String = _fixture_problem(setup, wall)
		assert_str(problem).override_failure_message("fixture: " + problem).is_empty()
		ItemRig.apply(setup, wall)
		var member: Rig.Member = setup.members[0]
		var target: Vector3 = Vector3(
			0.25, ItemRig.height_in_band(setup, member, 0.25, line_z), line_z
		)
		var track: ItemRig.Track = ItemRig.follow(setup, target, RUN_S)
		var label: String = "wall, %s" % id
		(
			assert_float(ItemRig.inside_run(track, wall))
			. override_failure_message(label + ": inside the wall")
			. is_less_equal(0.0)
		)
		(
			assert_float(ItemRig.reached_x(track, 0.2))
			. override_failure_message(label + ": never got round the wall")
			. is_greater_equal(0.0)
		)
		assert_int(track.smooth.total()).override_failure_message(track.smooth.report()).is_equal(0)
		(
			assert_float(ItemRig.slow_streak(track, _arrival_of(track, target, member)))
			. override_failure_message(label + ": slow for too long before arriving")
			. is_less_equal(ItemRig.SLOW_LIMIT_S)
		)


func test_168_corydoras_in_a_u_shaped_pocket_of_touching_boxes_are_never_trapped() -> void:
	if not _available():
		return
	var uids: Array[String] = Rig.uids(3)
	var probe: Rig.Setup = ItemRig.open_one(FishApi.CORY, 0.0, 0.0)
	if probe == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return
	var water: float = probe.water_line
	var pocket: Array[ItemRig.Box] = [
		ItemRig.slab("b7000001", Vector2(-0.05, -0.20), Vector2(0.05, -0.13), water),
		ItemRig.slab("b7000002", Vector2(-0.12, -0.20), Vector2(-0.05, 0.0), water),
		ItemRig.slab("b7000003", Vector2(0.05, -0.20), Vector2(0.12, 0.0), water),
	]
	var spots: Array[Vector2] = [Vector2(-0.02, -0.10), Vector2(0.02, -0.10), Vector2(0.0, -0.05)]
	var entries: Array = []
	for index: int in 3:
		var member: Rig.Member = Rig.member_of(FishApi.CORY, uids[index])
		var height: float = ItemRig.height_in_band(
			probe, member, spots[index].x, spots[index].y, 0.5
		)
		var pose: Object = Api.pose_of(Vector3(spots[index].x, height, spots[index].y), 0.0)
		entries.append(Rig.entry(FishApi.CORY, uids[index], null, pose))
	var setup: Rig.Setup = Rig.open(Rig.LARGE, entries)
	if setup == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return
	ItemRig.apply(setup, pocket)
	var obs: Rig.Observer = Rig.Observer.new(setup)
	var smooth: Rig.Smooth = Rig.Smooth.new(setup.members)
	var left: PackedByteArray = PackedByteArray()
	var inside_run: PackedFloat64Array = PackedFloat64Array()
	var inside_worst: PackedFloat64Array = PackedFloat64Array()
	var slow_run: PackedFloat64Array = PackedFloat64Array()
	var slow_worst: PackedFloat64Array = PackedFloat64Array()
	inside_run.resize(3)
	inside_worst.resize(3)
	slow_run.resize(3)
	slow_worst.resize(3)
	left.resize(3)
	for index: int in roundi(POCKET_S / Rig.STEP):
		setup.sim.call("step", Rig.STEP)
		obs.read()
		smooth.check(obs, (index + 1) * Rig.STEP, Rig.STEP)
		for fish: int in 3:
			var at: Vector3 = obs.position[fish]
			if at.z > 0.0 or absf(at.x) > 0.05:
				left[fish] = 1
			var hit: bool = false
			for box: ItemRig.Box in pocket:
				hit = hit or (obs.recovering[fish] == 0 and box.inside(at))
			inside_run[fish] = inside_run[fish] + Rig.STEP if hit else 0.0
			inside_worst[fish] = maxf(inside_worst[fish], inside_run[fish])
			var top: float = setup.members[fish].top
			var slow: bool = (
				obs.intends[fish] == 1 and obs.speed[fish] < top * ItemRig.SLOW_FRACTION
			)
			slow_run[fish] = slow_run[fish] + Rig.STEP if slow else 0.0
			slow_worst[fish] = maxf(slow_worst[fish], slow_run[fish])
	assert_int(smooth.total()).override_failure_message(smooth.report()).is_equal(0)
	for fish: int in 3:
		(
			assert_int(left[fish])
			. override_failure_message("fish %d never left the pocket" % fish)
			. is_equal(1)
		)
		(
			assert_float(inside_worst[fish])
			. override_failure_message("fish %d inside a wall" % fish)
			. is_less_equal(ItemRig.INSIDE_LIMIT_S)
		)
		(
			assert_float(slow_worst[fish])
			. override_failure_message("fish %d stuck" % fish)
			. is_less_equal(ItemRig.SLOW_LIMIT_S)
		)


func test_168_a_gap_of_0_95_x_the_need_still_turns_the_fish_back_and_it_goes_round() -> void:
	if not _available():
		return
	for id: StringName in FishApi.IDS:
		var member: Rig.Member = Rig.member_of(id, Rig.uids(1)[0])
		if member == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var gap: float = ItemRig.need(member) * NEAR
		assert_float(gap).override_failure_message("the item radius ratio is missing").is_greater(
			0.0
		)
		_expect_turn_back(_channel(id, gap, Rig.STEP, TURN_BACK_S), gap, "0.95 x need, %s" % id)


## Two catalog clay amphoras (9 x 8 cm, 14 cm high, scale 1) side by side along z with `gap` between
## their facing faces, and an angelfish sent along x through the gap to a target beyond them: the
## owner's report of #172 (the angelfish stayed turning in front of two amphoras).
func _amphora_run(gap: float, seconds: float, tall: bool = false) -> Dictionary:
	var probe: Rig.Setup = ItemRig.open_one(FishApi.ANGEL, 0.0, 0.0)
	if probe == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return {}
	var ends: Vector2 = _ends(probe, AMPHORA_HALF_LENGTH_M)
	var setup: Rig.Setup = ItemRig.open_one(FishApi.ANGEL, ends.x, 0.0)
	var member: Rig.Member = setup.members[0]
	var definition: ItemDefinition = ItemRig.catalog().get_definition(ItemRig.AMPHORA)
	var offset: float = gap / 2.0 + definition.footprint_cm.z / 200.0
	var obstacles: Array = []
	var boxes: Array[ItemRig.Box] = []
	for index: int in 2:
		var z: float = offset if index == 1 else -offset
		var item: PlacedItem = Factory.item(
			"d200000%d" % index, ItemRig.AMPHORA, Vector3(0.0, 0.0, z), 0.0, 1.0
		)
		if tall:
			# The same footprint at water-line height: the fish cannot swim over it.
			boxes.append(
				ItemRig.water_box(item.uid, ItemRig.AMPHORA, 0.0, z, 0.0, setup.water_line)
			)
			obstacles.append(boxes[index].obstacle())
		else:
			var base: float = float(setup.surface.call(0.0, z))
			obstacles.append(ItemApi.from_item(item, definition, base))
			boxes.append(ItemRig.item_box(item, setup.surface))
	ItemApi.set_obstacles(setup.sim, ItemApi.set_of(obstacles))
	var target: Vector3 = Vector3(ends.y, ItemRig.height_in_band(setup, member, ends.y, 0.0), 0.0)
	var track: ItemRig.Track = ItemRig.follow(setup, target, seconds)
	return {
		"track": track,
		"boxes": boxes,
		"member": member,
		"far": AMPHORA_HALF_LENGTH_M,
		"target": target,
		"gap_top": boxes[0].top,
		"setup": setup,
	}


func _angel_gap(factor: float) -> float:
	var member: Rig.Member = Rig.member_of(FishApi.ANGEL, Rig.uids(1)[0])
	if member == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return -1.0
	return ItemRig.need(member) * factor


## The owner's report with the real amphoras (14 cm) at 0.8 x the need: they reach into the
## angelfish band, so the fish cannot swim over them, and the pair (19.5 cm wide) leaves no route
## round in the large tank (code-reviewer ruling: the angelfish usable depth is 17.8 cm and the
## planner finds none). It is a no-route case like the tall twin: the fish never enters the gap,
## never sits inside an amphora, never swims over one, does not circle and is not stalled.
func test_168_an_angelfish_at_two_amphoras_with_a_gap_under_its_need_has_no_route_and_stays_out(
) -> void:
	if not _available():
		return
	var gap: float = _angel_gap(NARROW)
	if gap <= 0.0:
		return
	var run: Dictionary = _amphora_run(gap, TURN_BACK_S)
	if run.is_empty():
		return
	var depth: float = ItemRig.footprint_cm(ItemRig.AMPHORA).z / 100.0
	(
		assert_str(ItemRig.route_problem(run["setup"], run["member"], gap, depth))
		. override_failure_message(
			"fixture: the layout must have no route round (the test is about the no-route case)"
		)
		. is_not_empty()
	)
	var label: String = "angelfish, amphoras, 0.8 x need, no route"
	_check_common(run, label)
	_expect_never_over(run, label)
	var track: ItemRig.Track = run["track"]
	var far: float = float(run["far"])
	(
		assert_bool(
			ItemRig.entered_gap(track, -far, far, gap / 2.0, float(run.get("gap_top", INF)))
		)
		. override_failure_message(label + ": entered the gap")
		. is_false()
	)
	(
		assert_int(int(track.smooth.violations.get("flips", 0)))
		. override_failure_message(label + ": heading flips")
		. is_equal(0)
	)
	(
		assert_float(ItemRig.slow_streak(track))
		. override_failure_message(label + ": slow for more than 6 s")
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)


## Reaches the target without circling: no flips, never inside a box, not slow for more than 6 s
## before arriving. Going through the gap or round the items is allowed; going over an item that
## reaches into the band is not.
func _expect_reach(run: Dictionary, label: String) -> void:
	if run.is_empty():
		return
	_check_common(run, label)
	_expect_never_over(run, label)
	var track: ItemRig.Track = run["track"]
	var member: Rig.Member = run["member"]
	var target: Vector3 = run["target"]
	var arrived: int = _arrival_of(track, target, member)
	(
		assert_int(arrived)
		. override_failure_message(label + ": never reached the target")
		. is_greater_equal(0)
	)
	(
		assert_int(int(track.smooth.violations.get("flips", 0)))
		. override_failure_message(label + ": heading flips")
		. is_equal(0)
	)
	(
		assert_float(ItemRig.slow_streak(track, arrived))
		. override_failure_message(label + ": slow for too long before arriving")
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)


func test_168_an_angelfish_reaches_its_target_past_two_amphoras_with_a_gap_of_1_1_x_its_need(
) -> void:
	if not _available():
		return
	var gap: float = _angel_gap(1.1)
	if gap > 0.0:
		_expect_reach(_amphora_run(gap, TURN_BACK_S), "angelfish, amphoras, 1.1 x need")


## The same footprints at water-line height, so the fish cannot swim over them. At 0.8 x the need
## the room beside the two 8 cm deep boxes is under the radius: the layout has no route round, so
## only the safe behaviour is asserted (never in the gap, never inside, calm, not stalled).
func test_168_an_angelfish_at_two_water_line_amphoras_with_no_route_stays_out_calm_and_moving(
) -> void:
	if not _available():
		return
	var gap: float = _angel_gap(NARROW)
	if gap <= 0.0:
		return
	var run: Dictionary = _amphora_run(gap, TURN_BACK_S, true)
	if run.is_empty():
		return
	var setup: Rig.Setup = run["setup"]
	var member: Rig.Member = run["member"]
	var depth: float = ItemRig.footprint_cm(ItemRig.AMPHORA).z / 100.0
	(
		assert_str(ItemRig.route_problem(setup, member, gap, depth))
		. override_failure_message(
			"fixture: the layout must have no route round (the test is about the no-route case)"
		)
		. is_not_empty()
	)
	_check_common(run, "angelfish, tall, no route")
	var track: ItemRig.Track = run["track"]
	(
		assert_bool(
			ItemRig.entered_gap(track, -AMPHORA_HALF_LENGTH_M, AMPHORA_HALF_LENGTH_M, gap / 2.0)
		)
		. override_failure_message("angelfish, tall, no route: entered the gap")
		. is_false()
	)
	(
		assert_int(int(track.smooth.violations.get("flips", 0)))
		. override_failure_message("angelfish, tall, no route: heading flips")
		. is_equal(0)
	)
	(
		assert_float(ItemRig.slow_streak(track))
		. override_failure_message("angelfish, tall, no route: slow for more than 6 s")
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)


func test_168_an_angelfish_swims_through_two_water_line_amphoras_with_a_gap_of_1_1_x_its_need(
) -> void:
	if not _available():
		return
	var gap: float = _angel_gap(1.1)
	if gap > 0.0:
		_expect_pass(_amphora_run(gap, RUN_S, true), gap, "angelfish, tall, 1.1 x need")


## The owner's report of #172 as a cruising fish (BA decision, code review round 4): in the medium
## tank a cruising angelfish (no override) next to two catalog amphoras in the middle must still
## visit both halves of the tank, over the amphoras or through the gap, 180 s after settling,
## without stalling, circling or entering a box. The first run is the control without items.
func _cruise(factor: float, with_items: bool, tall: bool = false) -> Dictionary:
	var setup: Rig.Setup = ItemRig.open_one(
		FishApi.ANGEL, -CRUISE_START_X, 0.0, 0.5, MEDIUM, PI / 2.0
	)
	if setup == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return {}
	var member: Rig.Member = setup.members[0]
	var boxes: Array[ItemRig.Box] = []
	if with_items:
		var definition: ItemDefinition = ItemRig.catalog().get_definition(ItemRig.AMPHORA)
		var offset: float = ItemRig.need(member) * factor / 2.0 + definition.footprint_cm.z / 200.0
		var obstacles: Array = []
		for index: int in 2:
			var z: float = offset if index == 1 else -offset
			var item: PlacedItem = Factory.item(
				"d300000%d" % index, ItemRig.AMPHORA, Vector3(0.0, 0.0, z), 0.0, 1.0
			)
			if tall:
				# The same footprint at water-line height: the fish cannot swim over it.
				var box: ItemRig.Box = ItemRig.water_box(
					item.uid, ItemRig.AMPHORA, 0.0, z, 0.0, setup.water_line
				)
				boxes.append(box)
				obstacles.append(box.obstacle())
				continue
			var base: float = float(setup.surface.call(0.0, z))
			obstacles.append(ItemApi.from_item(item, definition, base))
			boxes.append(ItemRig.item_box(item, setup.surface))
		ItemApi.set_obstacles(setup.sim, ItemApi.set_of(obstacles))
	Rig.run(setup, CRUISE_SETTLE_S)
	return {
		"track": ItemRig.record(setup, CRUISE_S),
		"boxes": boxes,
		"setup": setup,
		"member": member,
	}


func _expect_cruise(run: Dictionary, label: String) -> void:
	if run.is_empty():
		return
	var track: ItemRig.Track = run["track"]
	var boxes: Array[ItemRig.Box] = run["boxes"]
	var low: float = INF
	var high: float = -INF
	for point: Vector3 in track.pos:
		low = minf(low, point.x)
		high = maxf(high, point.x)
	(
		assert_float(low)
		. override_failure_message(
			"%s: never reached the left half (x < -0.1), min x %.3f" % [label, low]
		)
		. is_less(-CRUISE_HALF_M)
	)
	(
		assert_float(high)
		. override_failure_message(
			"%s: never reached the right half (x > 0.1), max x %.3f" % [label, high]
		)
		. is_greater(CRUISE_HALF_M)
	)
	(
		assert_float(ItemRig.slow_streak(track))
		. override_failure_message("%s: slow for more than 6 s while it intends to move" % label)
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)
	(
		assert_int(int(track.smooth.violations.get("flips", 0)))
		. override_failure_message("%s: heading flips" % label)
		. is_equal(0)
	)
	(
		assert_float(ItemRig.inside_run(track, boxes))
		. override_failure_message("%s: the centre was inside a box" % label)
		. is_less_equal(0.0)
	)
	var clip: String = ItemRig.clip_problem(track, boxes)
	assert_str(clip).override_failure_message("%s: %s" % [label, clip]).is_empty()


func test_168_control_a_cruising_angelfish_in_the_medium_tank_visits_both_halves_without_items(
) -> void:
	if not _available():
		return
	_expect_cruise(_cruise(0.0, false), "control, no items")


## Owner decision (ADR 0016 Amendment 3): the 14 cm clay amphoras reach into the angelfish band, so
## they are ordinary obstacles. At 0.8 x the need the gap is closed: the fish never enters it, is
## never inside an amphora, stays calm and is never stalled for more than 6 s. It may go round.
func test_168_a_cruising_angelfish_with_two_amphoras_and_a_gap_of_0_8_x_its_need_stays_out_calm(
) -> void:
	if not _available():
		return
	var run: Dictionary = _cruise(NARROW, true)
	if run.is_empty():
		return
	_expect_never_over(run, "cruising angelfish, closed gap")
	var track: ItemRig.Track = run["track"]
	var boxes: Array[ItemRig.Box] = run["boxes"]
	var gap: float = _angel_gap(NARROW)
	(
		assert_bool(
			ItemRig.entered_gap(track, -AMPHORA_HALF_LENGTH_M, AMPHORA_HALF_LENGTH_M, gap / 2.0)
		)
		. override_failure_message("cruising angelfish, closed gap: entered the gap")
		. is_false()
	)
	(
		assert_float(ItemRig.inside_run(track, boxes))
		. override_failure_message(
			"cruising angelfish, closed gap: the centre was inside an amphora"
		)
		. is_less_equal(0.0)
	)
	(
		assert_float(ItemRig.slow_streak(track))
		. override_failure_message("cruising angelfish, closed gap: slow for more than 6 s")
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)
	(
		assert_int(int(track.smooth.violations.get("flips", 0)))
		. override_failure_message("cruising angelfish, closed gap: heading flips")
		. is_equal(0)
	)
	assert_int(track.smooth.total()).override_failure_message(track.smooth.report()).is_equal(0)
	assert_int(track.limits.total()).override_failure_message(track.limits.report()).is_equal(0)


## At 1.25 x the need the gap is open: the angelfish passes through it (never over the amphoras,
## which are not below its band) and visits both halves of the tank.
func test_168_a_cruising_angelfish_passes_through_the_gap_of_two_amphoras_of_1_25_x_its_need(
) -> void:
	if not _available():
		return
	var run: Dictionary = _cruise(WIDE, true)
	_expect_cruise(run, "cruising angelfish, amphoras 1.25 x need")
	if run.is_empty():
		return
	var track: ItemRig.Track = run["track"]
	var boxes: Array[ItemRig.Box] = run["boxes"]
	var gap: float = _angel_gap(WIDE)
	var over: int = 0
	for point: Vector3 in track.pos:
		for box: ItemRig.Box in boxes:
			if box.plan_inside(point.x, point.z):
				over += 1
	(
		assert_int(over)
		. override_failure_message(
			"swam over an amphora, it must pass through the gap: %d steps" % over
		)
		. is_equal(0)
	)
	(
		assert_bool(
			ItemRig.entered_gap(track, -AMPHORA_HALF_LENGTH_M, AMPHORA_HALF_LENGTH_M, gap / 2.0)
		)
		. override_failure_message("never went through the open gap")
		. is_true()
	)


## The same cruise with water-line boxes the fish cannot pass over: it has to thread the open gap
## (or go round) and visit both halves, so a pass-over cannot hide a defect of the open gap.
func test_168_a_cruising_angelfish_passes_two_water_line_amphoras_with_a_gap_of_1_25_x_its_need(
) -> void:
	if not _available():
		return
	var run: Dictionary = _cruise(WIDE, true, true)
	if run.is_empty():
		return
	var boxes: Array[ItemRig.Box] = run["boxes"]
	var track: ItemRig.Track = run["track"]
	var problem: String = ItemRig.tall_problem(run["setup"], track.member, boxes[0], 0.0, 0.0)
	assert_str(problem).override_failure_message("fixture: " + problem).is_empty()
	_expect_cruise(run, "cruising angelfish, water-line amphoras 1.25 x need")
