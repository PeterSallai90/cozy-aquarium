extends GdUnitTestSuite
## #168 avoiding items (owner: developer; BA decisions Q1, Q7, Q9, round 2 item 1; ADR 0016): items
## are solid boxes for fish. A fish that meets an item higher than its whole depth band goes round
## it, never over and never through (all three species with the water-line test box, plus the
## bronze corydoras against the 14 cm clay amphora); a low item (the 6 cm river stone for the neon
## tetra) may be passed over with a small detour, and the twin with the full-height box shows the
## bigger detour; a school splits around a rock and regroups without freezing or oscillating; an
## item that is deleted gives its space back at once; every smoothness cap of #35 still holds. The
## runs hold at the steps 1/30, 1/60 and 1/144 s. Test decisions: the pure simulation with the #35
## seeds (uids 12345, steering 777) in the large tank; "never inside" is the centre-point rule of
## the
## acceptance criteria against the independent Box oracle (a water-line box is inside whenever the
## centre is over its footprint); each test box asserts its precondition from the band first; the
## fish is sent with the #35 override seam and the line to the target is z = 0.

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const FishApi := preload("res://tests/helpers/fish_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const Factory := preload("res://tests/helpers/factory.gd")

const SLOW_STEP := 1.0 / 30.0
const FAST_STEP := 1.0 / 144.0
const RUN_S := 30.0
const START_X := -0.35
const TARGET_X := 0.35
const GLASS_GAP := 0.02
const PASS_START_X := -0.2
const PASS_TARGET_X := 0.2
const BAND_LOW := 0.3
const BAND_HIGH := 0.7
const SCHOOL_COUNT := 8
const SCHOOL_SETTLE_S := 30.0
const SCHOOL_RUN_S := 60.0
const SCHOOL_NEAR_BL := 3.0
const SCHOOL_FAR_BL := 6.0
const FREED_START_X := -0.12


func _available() -> bool:
	assert_bool(ItemApi.available()).override_failure_message(ItemApi.missing_message()).is_true()
	return ItemApi.available()


## Start and target of a fish in the channel along the x axis, kept inside the glass limit.
func _ends(setup: Rig.Setup) -> Vector2:
	var limit: float = 0.5 - float(setup.members[0].extents.get("horizontal_radius_m")) - GLASS_GAP
	return Vector2(-minf(-START_X, limit), minf(TARGET_X, limit))


## Runs one fish at a box and checks the outcome of a detour. Returns the track (null on a
## problem that was already asserted).
func _round(
	id: StringName, box: ItemRig.Box, obstacles: Object, step: float, label: String
) -> ItemRig.Track:
	var setup: Rig.Setup = ItemRig.open_one(id, START_X, 0.0)
	if setup == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return null
	var member: Rig.Member = setup.members[0]
	var ends: Vector2 = _ends(setup)
	setup = ItemRig.open_one(id, ends.x, 0.0)
	var problem: String = ItemRig.tall_problem(setup, member, box, 0.0, 0.0)
	assert_str(problem).override_failure_message("fixture: " + problem).is_empty()
	ItemApi.set_obstacles(setup.sim, obstacles)
	var target: Vector3 = Vector3(ends.y, ItemRig.height_in_band(setup, member, ends.y, 0.0), 0.0)
	var track: ItemRig.Track = ItemRig.follow(setup, target, RUN_S, step)
	_check_round(track, box, label, target, member)
	return track


## The first sample within the arrival distance of the target (-1: never arrived).
func _arrived(track: ItemRig.Track, target: Vector3, member: Rig.Member) -> int:
	var arrival: float = ItemApi.tuning_number(Api.tuning(), "detour_radius_bl") * member.length_m
	return ItemRig.arrival_index(track, target, arrival)


func _check_round(
	track: ItemRig.Track, box: ItemRig.Box, label: String, target: Vector3, member: Rig.Member
) -> void:
	(
		assert_int(ItemRig.samples_inside(track, box))
		. override_failure_message("%s: the centre was inside the box" % label)
		. is_equal(0)
	)
	(
		assert_int(track.smooth.total())
		. override_failure_message("%s: a cap broke: %s" % [label, track.smooth.report()])
		. is_equal(0)
	)
	(
		assert_int(track.limits.total())
		. override_failure_message("%s: a hard limit broke: %s" % [label, track.limits.report()])
		. is_equal(0)
	)
	(
		assert_float(ItemRig.reached_x(track, box.centre.x + box.half.x))
		. override_failure_message("%s: never got past the box within %.0f s" % [label, RUN_S])
		. is_greater_equal(0.0)
	)
	(
		assert_float(ItemRig.detour(track, 0.0))
		. override_failure_message("%s: no detour round the box" % label)
		. is_greater_equal(box.half.y)
	)
	(
		assert_float(ItemRig.slow_streak(track, _arrived(track, target, member)))
		. override_failure_message("%s: slow for too long before arriving" % label)
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)


func _tall_case(step: float) -> void:
	if not _available():
		return
	for id: StringName in FishApi.IDS:
		var probe: Rig.Setup = ItemRig.open_one(id, START_X, 0.0)
		if probe == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var box: ItemRig.Box = ItemRig.water_box(
			"b1000001", ItemRig.STONE, 0.0, 0.0, 0.0, probe.water_line
		)
		_round(id, box, ItemRig.obstacle_set([box]), step, "%s at 1/%d" % [id, roundi(1.0 / step)])
	var setup: Rig.Setup = ItemRig.open_one(FishApi.CORY, START_X, 0.0)
	var amphora: PlacedItem = Factory.item("b1000002", ItemRig.AMPHORA, Vector3.ZERO, 0.0, 1.0)
	var definition: ItemDefinition = ItemRig.catalog().get_definition(ItemRig.AMPHORA)
	var surface: float = float(setup.surface.call(0.0, 0.0))
	var made: Object = ItemApi.from_item(amphora, definition, surface)
	assert_object(made).override_failure_message("from_item gave no obstacle").is_not_null()
	if made == null:
		return
	var oracle: ItemRig.Box = ItemRig.item_box(amphora, setup.surface)
	_round(
		FishApi.CORY,
		oracle,
		ItemApi.set_of([made]),
		step,
		"corydoras and the amphora at 1/%d" % roundi(1.0 / step)
	)


func test_168_an_item_higher_than_the_whole_band_is_gone_round_by_all_three_species_at_1_60(
) -> void:
	_tall_case(Rig.STEP)


func test_168_an_item_higher_than_the_whole_band_is_gone_round_at_1_30() -> void:
	_tall_case(SLOW_STEP)


func test_168_an_item_higher_than_the_whole_band_is_gone_round_at_1_144() -> void:
	_tall_case(FAST_STEP)


## The pass-over run of the neon tetra at the stone (6 cm, catalog) or at the full-height box.
func _pass_run(step: float, full_height: bool) -> Dictionary:
	var uid_target: RandomNumberGenerator = RandomNumberGenerator.new()
	uid_target.seed = Rig.SIM_SEED
	var start_fraction: float = lerpf(BAND_LOW, BAND_HIGH, uid_target.randf())
	var end_fraction: float = lerpf(BAND_LOW, BAND_HIGH, uid_target.randf())
	var setup: Rig.Setup = ItemRig.open_one(FishApi.NEON, PASS_START_X, 0.0, start_fraction)
	if setup == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return {}
	var member: Rig.Member = setup.members[0]
	var stone: PlacedItem = Factory.item("b2000001", ItemRig.STONE, Vector3.ZERO, 0.0, 1.0)
	var box: ItemRig.Box = ItemRig.item_box(stone, setup.surface)
	var obstacle: Object = null
	if full_height:
		box = ItemRig.water_box("b2000002", ItemRig.STONE, 0.0, 0.0, 0.0, setup.water_line)
		obstacle = box.obstacle()
	else:
		var definition: ItemDefinition = ItemRig.catalog().get_definition(ItemRig.STONE)
		obstacle = ItemApi.from_item(stone, definition, float(setup.surface.call(0.0, 0.0)))
	assert_object(obstacle).override_failure_message("obstacle missing").is_not_null()
	if obstacle == null:
		return {}
	if full_height:
		var problem: String = ItemRig.tall_problem(setup, member, box, 0.0, 0.0)
		assert_str(problem).override_failure_message("fixture: " + problem).is_empty()
	else:
		# The precondition from the model (BA decision 7282049597): the stone lies below the whole
		# reachable band, band_min - band_margin_m >= top + r_v.
		var margin: float = ItemApi.tuning_number(Api.tuning(), "band_margin_m")
		var clearance: float = box.top + ItemRig.radius_v(member)
		(
			assert_float(ItemRig.band_low(setup, member, 0.0, 0.0) - margin)
			. override_failure_message(
				"fixture: band_min - band_margin_m must be at least the stone top plus r_v"
			)
			. is_greater_equal(clearance)
		)
	ItemApi.set_obstacles(setup.sim, ItemApi.set_of([obstacle]))
	var target: Vector3 = Vector3(
		PASS_TARGET_X, ItemRig.height_in_band(setup, member, PASS_TARGET_X, 0.0, end_fraction), 0.0
	)
	var track: ItemRig.Track = ItemRig.follow(setup, target, RUN_S, step)
	return {"track": track, "box": box, "member": member}


func _pass_over(step: float) -> void:
	if not _available():
		return
	var run: Dictionary = _pass_run(step, false)
	if run.is_empty():
		return
	var track: ItemRig.Track = run["track"]
	var box: ItemRig.Box = run["box"]
	var member: Rig.Member = run["member"]
	var label: String = "tetra over the stone at 1/%d" % roundi(1.0 / step)
	(
		assert_int(ItemRig.samples_inside(track, box))
		. override_failure_message(label + ": the centre was inside the box")
		. is_equal(0)
	)
	(
		assert_float(ItemRig.reached_x(track, PASS_TARGET_X - 0.02))
		. override_failure_message(label + ": never reached the target")
		. is_greater_equal(0.0)
	)
	(
		assert_float(ItemRig.detour(track, 0.0))
		. override_failure_message(label + ": detour over 1.0 x the adult length")
		. is_less_equal(member.length_m)
	)
	var boxes: Array[ItemRig.Box] = [box]
	var clip: String = ItemRig.clip_problem(track, boxes)
	assert_str(clip).override_failure_message("%s: %s" % [label, clip]).is_empty()
	var clearance: float = box.top + ItemRig.radius_v(member)
	var above: int = 0
	for point: Vector3 in track.pos:
		if box.plan_inside(point.x, point.z) and point.y >= clearance:
			above += 1
	(
		assert_int(above)
		. override_failure_message(label + ": never above the footprint at top + vertical radius")
		. is_greater(0)
	)
	(
		assert_int(track.smooth.total())
		. override_failure_message("%s: a cap broke: %s" % [label, track.smooth.report()])
		. is_equal(0)
	)
	assert_int(track.limits.total()).override_failure_message(track.limits.report()).is_equal(0)


func _pass_twin(step: float) -> void:
	if not _available():
		return
	var run: Dictionary = _pass_run(step, true)
	if run.is_empty():
		return
	var track: ItemRig.Track = run["track"]
	var box: ItemRig.Box = run["box"]
	var member: Rig.Member = run["member"]
	var label: String = "tetra at the full-height box at 1/%d" % roundi(1.0 / step)
	(
		assert_int(ItemRig.samples_inside(track, box))
		. override_failure_message(label + ": the centre was inside the box")
		. is_equal(0)
	)
	(
		assert_float(ItemRig.detour(track, 0.0))
		. override_failure_message(label + ": the detour must exceed 1.0 x the adult length")
		. is_greater(member.length_m)
	)
	(
		assert_float(ItemRig.reached_x(track, PASS_TARGET_X - 0.02))
		. override_failure_message(label + ": never reached the target")
		. is_greater_equal(0.0)
	)
	assert_int(track.smooth.total()).override_failure_message(track.smooth.report()).is_equal(0)


func test_168_a_low_stone_may_be_passed_over_with_a_small_detour_at_1_60() -> void:
	_pass_over(Rig.STEP)


func test_168_a_low_stone_may_be_passed_over_with_a_small_detour_at_1_30() -> void:
	_pass_over(SLOW_STEP)


func test_168_a_low_stone_may_be_passed_over_with_a_small_detour_at_1_144() -> void:
	_pass_over(FAST_STEP)


func test_168_the_twin_with_the_full_height_box_needs_a_bigger_detour_at_1_60() -> void:
	_pass_twin(Rig.STEP)


func test_168_the_twin_with_the_full_height_box_needs_a_bigger_detour_at_1_30() -> void:
	_pass_twin(SLOW_STEP)


func test_168_the_twin_with_the_full_height_box_needs_a_bigger_detour_at_1_144() -> void:
	_pass_twin(FAST_STEP)


func test_168_a_school_splits_round_a_rock_and_regroups_without_freezing_or_oscillating() -> void:
	if not _available():
		return
	var setup: Rig.Setup = Rig.open(Rig.LARGE, Rig.crowd(FishApi.NEON, SCHOOL_COUNT))
	if setup == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return
	var box: ItemRig.Box = ItemRig.water_box(
		"b3000001", ItemRig.STONE, 0.0, 0.0, 0.0, setup.water_line
	)
	for member: Rig.Member in setup.members:
		var problem: String = ItemRig.tall_problem(setup, member, box, 0.0, 0.0)
		assert_str(problem).override_failure_message("fixture: " + problem).is_empty()
	ItemRig.apply(setup, [box])
	var obs: Rig.Observer = Rig.Observer.new(setup)
	var smooth: Rig.Smooth = Rig.Smooth.new(setup.members)
	var limits: Rig.Limits = Rig.Limits.new(setup)
	var count: int = setup.members.size()
	var slow_run: PackedFloat64Array = PackedFloat64Array()
	var slow_worst: PackedFloat64Array = PackedFloat64Array()
	var inside_run: PackedFloat64Array = PackedFloat64Array()
	var inside_worst: PackedFloat64Array = PackedFloat64Array()
	slow_run.resize(count)
	slow_worst.resize(count)
	inside_run.resize(count)
	inside_worst.resize(count)
	var length: float = setup.members[0].length_m
	var settle_steps: int = roundi(SCHOOL_SETTLE_S / Rig.STEP)
	var total: int = settle_steps + roundi(SCHOOL_RUN_S / Rig.STEP)
	var per_second: int = roundi(1.0 / Rig.STEP)
	var means_run: PackedFloat64Array = PackedFloat64Array()
	var means_end: PackedFloat64Array = PackedFloat64Array()
	for index: int in total:
		setup.sim.call("step", Rig.STEP)
		var time: float = (index + 1) * Rig.STEP
		obs.read()
		smooth.check(obs, time, Rig.STEP)
		limits.check(obs, time, false)
		for fish: int in count:
			var member: Rig.Member = setup.members[fish]
			if obs.intends[fish] == 1 and obs.speed[fish] < member.top * ItemRig.SLOW_FRACTION:
				slow_run[fish] += Rig.STEP
				slow_worst[fish] = maxf(slow_worst[fish], slow_run[fish])
			else:
				slow_run[fish] = 0.0
			if obs.recovering[fish] == 0 and box.inside(obs.position[fish]):
				inside_run[fish] += Rig.STEP
				inside_worst[fish] = maxf(inside_worst[fish], inside_run[fish])
			else:
				inside_run[fish] = 0.0
		if index >= settle_steps and (index - settle_steps) % per_second == per_second - 1:
			var mean: float = Rig.mean(Rig.nearest_same_species(setup, obs)) / length
			means_run.append(mean)
			if time > SCHOOL_SETTLE_S + SCHOOL_RUN_S / 2.0:
				means_end.append(mean)
	(
		assert_int(smooth.total())
		. override_failure_message("a cap or the flip rule broke: %s" % smooth.report())
		. is_equal(0)
	)
	assert_int(limits.total()).override_failure_message(limits.report()).is_equal(0)
	for fish: int in count:
		(
			assert_float(inside_worst[fish])
			. override_failure_message("fish %d was inside the rock" % fish)
			. is_less_equal(ItemRig.INSIDE_LIMIT_S)
		)
		(
			assert_float(slow_worst[fish])
			. override_failure_message("fish %d stayed slow for %.1f s" % [fish, slow_worst[fish]])
			. is_less_equal(ItemRig.SLOW_LIMIT_S)
		)
	for mean: float in means_run:
		assert_float(mean).override_failure_message("the school spread over 6 BL").is_less_equal(
			SCHOOL_FAR_BL
		)
	(
		assert_float(Rig.mean(means_end))
		. override_failure_message("the school did not regroup within 3 body lengths")
		. is_less_equal(SCHOOL_NEAR_BL)
	)


func test_168_a_deleted_item_gives_its_space_back_at_once() -> void:
	if not _available():
		return
	var runs: Array[bool] = [true, false]
	var entered: Dictionary[bool, int] = {}
	for keep: bool in runs:
		var setup: Rig.Setup = ItemRig.open_one(FishApi.NEON, FREED_START_X, 0.0)
		if setup == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var member: Rig.Member = setup.members[0]
		var box: ItemRig.Box = ItemRig.water_box(
			"b4000001", ItemRig.STONE, 0.0, 0.0, 0.0, setup.water_line
		)
		ItemRig.apply(setup, [box])
		var target: Vector3 = Vector3(0.3, ItemRig.height_in_band(setup, member, 0.3, 0.0), 0.0)
		setup.sim.call("set_override", member.uid, target)
		Rig.run(setup, 0.5)
		if not keep:
			ItemApi.set_obstacles(setup.sim, ItemApi.empty_set())
		var track: ItemRig.Track = ItemRig.record(setup, 15.0)
		entered[keep] = ItemRig.samples_inside(track, box)
	(
		assert_int(entered[true])
		. override_failure_message("with the item in place the fish must not enter it")
		. is_equal(0)
	)
	(
		assert_int(entered[false])
		. override_failure_message("after the delete the fish never used the freed space")
		. is_greater(0)
	)
