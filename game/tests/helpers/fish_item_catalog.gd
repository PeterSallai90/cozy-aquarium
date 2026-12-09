extends RefCounted
## The checks of the #168 tests that more than one suite runs, and the catalog-wide seam (ADR 0016
## Amendment 5). The check bodies were moved here unchanged from test_fish_items_gaps.gd (channel,
## walk-in), test_fish_items_avoid.gd (tall box) and test_fish_items_recovery.gd (item placed over a
## fish): the same thresholds, constants and definitions, with `suite.assert_*` in place of
## `assert_*` and the suite as first argument. The reference suites call them with
## FishItemRig.REFERENCE_IDS, the catalog-wide suite with every species of the catalog.
##
## The species are read from the FishCatalog loader (FishApi.shipped()), never from the hand table
## of fish_species_table.gd (FishApi.IDS), so a species added to the catalog is covered with no test
## edit. Test helper only.

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const FishApi := preload("res://tests/helpers/fish_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")

## The largest group of a catalog-wide run (BA decision: the smallest reference group, 4 angelfish).
## A species with a smaller min_group_size runs with that many fish; none is raised, and a species
## is lowered only by an entry in LOWERED with its written reason.
const MAX_GROUP: int = 4
const LOWERED: Dictionary[StringName, int] = {}

## Constants of the moved bodies (same values as in the suites they came from).
const RUN_S := 30.0
const TURN_BACK_S := 60.0
const FREE_S := 10.0
const WALK_IN_S := 30.0
const GLASS_GAP := 0.02
const FREE_TOLERANCE := 0.9
const NARROW := 0.8
const WIDE := 1.25
const START_X := -0.35
const TARGET_X := 0.35
const FISH_X := 0.12
const NEAR_SLACK_M := 0.02
## The smallest item scale of the catalog (bottom-dweller check).
const SMALLEST_SCALE := 0.2

# --- the catalog ---


## The species ids of the catalog loader, in catalog order.
static func species_ids() -> Array[StringName]:
	var catalog: RefCounted = FishApi.shipped()
	if catalog == null:
		return []
	var ids: Array[StringName] = []
	ids.assign(catalog.call("get_ids"))
	return ids


## Not empty when the loader gives no species or skipped a definition (a skipped .tres would drop a
## species from the catalog-wide tests with no failure). Every catalog-wide test asserts it first.
static func enumeration_problem() -> String:
	var catalog: RefCounted = FishApi.shipped()
	if catalog == null:
		return "the fish catalog loader is missing"
	var ids: Array = catalog.call("get_ids")
	if ids.is_empty():
		return "the fish catalog has no species: the catalog-wide tests would test nothing"
	var skipped: Array = catalog.call("get_skipped")
	if not skipped.is_empty():
		return "the fish catalog skipped %d definition(s): %s" % [skipped.size(), str(skipped)]
	return ""


## The fish of a catalog-wide run: the species min_group_size, at most MAX_GROUP.
static func group_size(id: StringName) -> int:
	var minimum: int = int(FishApi.field(id, "min_group_size", 1))
	return LOWERED.get(id, clampi(minimum, 1, MAX_GROUP))


## The species of the bottom zone.
static func bottom_ids() -> Array[StringName]:
	var found: Array[StringName] = []
	for id: StringName in species_ids():
		if int(FishApi.field(id, "preferred_zone", 0)) == FishApi.ZONE_BOTTOM:
			found.append(id)
	return found


static func available(_suite: GdUnitTestSuite) -> bool:
	(
		GdUnitTestSuite
		. assert_bool(ItemApi.available())
		. override_failure_message(ItemApi.missing_message())
		. is_true()
	)
	return ItemApi.available()


static func branch_half_length() -> float:
	return ItemRig.footprint_cm(ItemRig.BRANCH).x / 200.0


## The start and the target x of a species: 30 cm before the mouth and beyond the far end, inside
## the glass limit.
static func channel_ends(setup: Rig.Setup, half_length: float = -1.0) -> Vector2:
	var limit: float = 0.5 - float(setup.members[0].extents.get("horizontal_radius_m")) - GLASS_GAP
	var reach: float = (
		(branch_half_length() if half_length < 0.0 else half_length) + ItemRig.GAP_FAR_M
	)
	return Vector2(-minf(reach, limit), minf(reach, limit))


static func gap_problem(setup: Rig.Setup, boxes: Array[ItemRig.Box], gap: float) -> String:
	var member: Rig.Member = setup.members[0]
	# A fish that passes the gap needs no route round the slabs; only a fish that turns back does.
	var route: String = ""
	if gap < ItemRig.need(member):
		route = ItemRig.route_problem(setup, member, gap)
	return route if not route.is_empty() else fixture_problem(setup, boxes)


static func fixture_problem(setup: Rig.Setup, boxes: Array[ItemRig.Box]) -> String:
	for box: ItemRig.Box in boxes:
		var problem: String = ItemRig.tall_problem(setup, setup.members[0], box, 0.0, 0.0)
		if not problem.is_empty():
			return problem
	return ""


## One channel run of a species through a gap of `gap` metres: {"track", "boxes", "member",
## "far", "target", "setup"}; empty when a class is missing.
static func channel_run(
	suite: GdUnitTestSuite, id: StringName, gap: float, step: float, seconds: float = RUN_S
) -> Dictionary:
	var probe: Rig.Setup = ItemRig.open_one(id, 0.0, 0.0)
	if probe == null:
		(
			GdUnitTestSuite
			. assert_bool(false)
			. override_failure_message("the steering classes are missing")
			. is_true()
		)
		return {}
	var ends: Vector2 = channel_ends(probe)
	var setup: Rig.Setup = ItemRig.open_one(id, ends.x, 0.0)
	var boxes: Array[ItemRig.Box] = ItemRig.channel(gap, setup.water_line)
	var problem: String = gap_problem(setup, boxes, gap)
	suite.assert_str(problem).override_failure_message("fixture: " + problem).is_empty()
	ItemRig.apply(setup, boxes)
	var member: Rig.Member = setup.members[0]
	var target: Vector3 = Vector3(ends.y, ItemRig.height_in_band(setup, member, ends.y, 0.0), 0.0)
	var track: ItemRig.Track = ItemRig.follow(setup, target, seconds, step)
	return {
		"track": track,
		"boxes": boxes,
		"member": member,
		"far": branch_half_length(),
		"target": target,
		"setup": setup,
	}


static func channel_check(suite: GdUnitTestSuite, run: Dictionary, label: String) -> void:
	var track: ItemRig.Track = run["track"]
	var boxes: Array[ItemRig.Box] = run["boxes"]
	(
		suite
		. assert_float(ItemRig.inside_run(track, boxes))
		. override_failure_message(label + ": the centre was inside a box")
		. is_less_equal(0.0)
	)
	(
		suite
		. assert_int(track.smooth.total())
		. override_failure_message("%s: a cap broke: %s" % [label, track.smooth.report()])
		. is_equal(0)
	)
	suite.assert_int(track.limits.total()).override_failure_message(track.limits.report()).is_equal(
		0
	)
	var clip: String = ItemRig.clip_problem(track, boxes)
	suite.assert_str(clip).override_failure_message("%s: %s" % [label, clip]).is_empty()


## Never over: no entry onto the footprint of an item the species may not pass over (the item
## reaches into its band), from outside and outside the recovery ease.
static func expect_never_over(suite: GdUnitTestSuite, run: Dictionary, label: String) -> void:
	var setup: Rig.Setup = run["setup"]
	var member: Rig.Member = run["member"]
	var overs: ItemRig.Overs = ItemRig.over_entries(
		run["track"], run["boxes"], ItemRig.blocked_uids(setup, member)
	)
	(
		suite
		. assert_int(overs.entries)
		. override_failure_message(
			"%s: swam over an item it cannot pass: %s" % [label, overs.report()]
		)
		. is_equal(0)
	)


static func expect_pass(suite: GdUnitTestSuite, run: Dictionary, gap: float, label: String) -> void:
	if run.is_empty():
		return
	channel_check(suite, run, label)
	var track: ItemRig.Track = run["track"]
	var far: float = float(run["far"])
	(
		suite
		. assert_float(ItemRig.reached_x(track, far))
		. override_failure_message("%s: should have passed the gap within %.0f s" % [label, RUN_S])
		. is_greater_equal(0.0)
	)
	(
		GdUnitTestSuite
		. assert_bool(
			ItemRig.entered_gap(track, -far, far, gap / 2.0, float(run.get("gap_top", INF)))
		)
		. override_failure_message("%s: the fish did not go through the gap" % label)
		. is_true()
	)


## Turns back: never in the channel, goes round the boxes to the far side outside the channel and
## arrives at the override target within 60 s, calm (BA decision after code review round 1).
static func expect_turn_back(
	suite: GdUnitTestSuite, run: Dictionary, gap: float, label: String
) -> void:
	if run.is_empty():
		return
	channel_check(suite, run, label)
	expect_never_over(suite, run, label)
	var track: ItemRig.Track = run["track"]
	var far: float = float(run["far"])
	var member: Rig.Member = run["member"]
	var target: Vector3 = run["target"]
	(
		GdUnitTestSuite
		. assert_bool(
			ItemRig.entered_gap(track, -far, far, gap / 2.0, float(run.get("gap_top", INF)))
		)
		. override_failure_message("%s: the fish entered the gap of %.1f cm" % [label, gap * 100.0])
		. is_false()
	)
	(
		suite
		. assert_int(int(track.smooth.violations.get("flips", 0)))
		. override_failure_message("%s: the fish circles at the mouth (heading flips)" % label)
		. is_equal(0)
	)
	var reached: float = ItemRig.reached_x(track, far)
	(
		suite
		. assert_float(reached)
		. override_failure_message("%s: the fish never went round to the far side in 60 s" % label)
		. is_greater_equal(0.0)
	)
	var arrival: float = ItemApi.tuning_number(Api.tuning(), "detour_radius_bl") * member.length_m
	var arrived: int = ItemRig.arrival_index(track, target, arrival)
	(
		suite
		. assert_float(ItemRig.slow_streak(track, arrived))
		. override_failure_message("%s: slow for too long before arriving, it is stuck" % label)
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)
	var nearest: float = INF
	for point: Vector3 in track.pos:
		nearest = minf(nearest, Vector2(point.x - target.x, point.z - target.z).length())
	(
		suite
		. assert_float(nearest)
		. override_failure_message("%s: never got within %.3f m of the target" % [label, arrival])
		. is_less_equal(arrival)
	)


static func arrival_of(track: ItemRig.Track, target: Vector3, member: Rig.Member) -> int:
	var arrival: float = ItemApi.tuning_number(Api.tuning(), "detour_radius_bl") * member.length_m
	return ItemRig.arrival_index(track, target, arrival)


static func free_ok(point: Vector3, boxes: Array[ItemRig.Box], member: Rig.Member) -> bool:
	return ItemRig.free_distance(point, boxes) >= ItemRig.radius_h(member) * FREE_TOLERANCE


static func expect_free_water(suite: GdUnitTestSuite, run: Dictionary, label: String) -> void:
	var track: ItemRig.Track = run["track"]
	var boxes: Array[ItemRig.Box] = run["boxes"]
	var member: Rig.Member = run["member"]
	var at_ten: Vector3 = track.pos[roundi(FREE_S / track.step)]
	(
		GdUnitTestSuite
		. assert_bool(free_ok(at_ten, boxes, member))
		. override_failure_message("%s: not in free water at 10 s, at %s" % [label, at_ten])
		. is_true()
	)
	(
		GdUnitTestSuite
		. assert_bool(free_ok(track.last(), boxes, member))
		. override_failure_message(
			"%s: not in free water at the end, at %s" % [label, track.last()]
		)
		. is_true()
	)
	(
		suite
		. assert_float(ItemRig.slow_streak(track))
		. override_failure_message("%s: slow for more than 6 s" % label)
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)


## Start and target of a fish in the channel along the x axis, kept inside the glass limit.
static func tall_ends(setup: Rig.Setup) -> Vector2:
	var limit: float = 0.5 - float(setup.members[0].extents.get("horizontal_radius_m")) - GLASS_GAP
	return Vector2(-minf(-START_X, limit), minf(TARGET_X, limit))


## Runs one fish at a box and checks the outcome of a detour. Returns the track (null on a
## problem that was already asserted).
static func tall_round(
	suite: GdUnitTestSuite,
	id: StringName,
	box: ItemRig.Box,
	obstacles: Object,
	step: float,
	label: String
) -> ItemRig.Track:
	var setup: Rig.Setup = ItemRig.open_one(id, START_X, 0.0)
	if setup == null:
		(
			GdUnitTestSuite
			. assert_bool(false)
			. override_failure_message("the steering classes are missing")
			. is_true()
		)
		return null
	var member: Rig.Member = setup.members[0]
	var ends: Vector2 = tall_ends(setup)
	setup = ItemRig.open_one(id, ends.x, 0.0)
	var problem: String = ItemRig.tall_problem(setup, member, box, 0.0, 0.0)
	suite.assert_str(problem).override_failure_message("fixture: " + problem).is_empty()
	ItemApi.set_obstacles(setup.sim, obstacles)
	var target: Vector3 = Vector3(ends.y, ItemRig.height_in_band(setup, member, ends.y, 0.0), 0.0)
	var track: ItemRig.Track = ItemRig.follow(setup, target, RUN_S, step)
	tall_check(suite, track, box, label, target, member)
	return track


## The first sample within the arrival distance of the target (-1: never arrived).
static func tall_arrived(track: ItemRig.Track, target: Vector3, member: Rig.Member) -> int:
	var arrival: float = ItemApi.tuning_number(Api.tuning(), "detour_radius_bl") * member.length_m
	return ItemRig.arrival_index(track, target, arrival)


static func tall_check(
	suite: GdUnitTestSuite,
	track: ItemRig.Track,
	box: ItemRig.Box,
	label: String,
	target: Vector3,
	member: Rig.Member
) -> void:
	(
		suite
		. assert_int(ItemRig.samples_inside(track, box))
		. override_failure_message("%s: the centre was inside the box" % label)
		. is_equal(0)
	)
	(
		suite
		. assert_int(track.smooth.total())
		. override_failure_message("%s: a cap broke: %s" % [label, track.smooth.report()])
		. is_equal(0)
	)
	(
		suite
		. assert_int(track.limits.total())
		. override_failure_message("%s: a hard limit broke: %s" % [label, track.limits.report()])
		. is_equal(0)
	)
	(
		suite
		. assert_float(ItemRig.reached_x(track, box.centre.x + box.half.x))
		. override_failure_message("%s: never got past the box within %.0f s" % [label, RUN_S])
		. is_greater_equal(0.0)
	)
	(
		suite
		. assert_float(ItemRig.detour(track, 0.0))
		. override_failure_message("%s: no detour round the box" % label)
		. is_greater_equal(box.half.y)
	)
	(
		suite
		. assert_float(ItemRig.slow_streak(track, tall_arrived(track, target, member)))
		. override_failure_message("%s: slow for too long before arriving" % label)
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)


## The index of the first sample after the ease (the first not recovering after a recovering one).
static func ease_end(track: ItemRig.Track) -> int:
	var started: bool = false
	for index: int in track.pos.size():
		if track.recovering[index] == 1:
			started = true
		elif started:
			return index
	return track.pos.size() - 1


## Applies `before`, then `after` to a hovering fish at (x, z) and records the ease. Checks every
## rule of the criterion; `bound` is the nearest-point distance allowed (0 for the default).
static func ease_case(
	suite: GdUnitTestSuite,
	id: StringName,
	before_boxes: Array[ItemRig.Box],
	after_boxes: Array[ItemRig.Box],
	step: float,
	label: String,
	paused: bool = false,
	at: Vector2 = Vector2(FISH_X, 0.02),
	bound: float = 0.0
) -> ItemRig.Track:
	var setup: Rig.Setup = ItemRig.open_one(id, at.x, at.y, 0.5, Rig.LARGE, 0.5)
	if setup == null:
		(
			GdUnitTestSuite
			. assert_bool(false)
			. override_failure_message("the steering classes are missing")
			. is_true()
		)
		return null
	var member: Rig.Member = setup.members[0]
	var start: Vector3 = Api.vector(Rig.state_of(setup, member.uid), "position")
	if not before_boxes.is_empty():
		ItemRig.apply(setup, before_boxes)
	var overlapped: ItemRig.Box = null
	for box: ItemRig.Box in after_boxes:
		if box.inside(start):
			overlapped = box
	(
		suite
		. assert_object(overlapped)
		. override_failure_message("fixture: no box on the fish")
		. is_not_null()
	)
	if overlapped == null:
		return null
	if paused:
		setup.sim.call("set_paused", true)
	ItemApi.set_obstacles(setup.sim, ItemRig.obstacle_set(after_boxes))
	var state: Object = Rig.state_of(setup, member.uid)
	(
		GdUnitTestSuite
		. assert_bool(Api.flag(state, "recovering"))
		. override_failure_message(label + ": the ease did not start in the step of the change")
		. is_true()
	)
	var track: ItemRig.Track = ItemRig.record(setup, ItemRig.EASE_LIMIT_S + step, step)
	check_ease(suite, track, after_boxes, overlapped, member, label, bound)
	return track


static func check_ease(
	suite: GdUnitTestSuite,
	track: ItemRig.Track,
	boxes: Array[ItemRig.Box],
	overlapped: ItemRig.Box,
	member: Rig.Member,
	label: String,
	bound: float
) -> void:
	var problems: String = ItemRig.ease_problems(track)
	suite.assert_str(problems).override_failure_message("%s: %s" % [label, problems]).is_empty()
	var end: int = ease_end(track)
	(
		suite
		. assert_int(track.recovering[track.pos.size() - 1])
		. override_failure_message(label + ": still recovering after 2 s")
		. is_equal(0)
	)
	(
		suite
		. assert_int(track.smooth.total())
		. override_failure_message("%s: a cap broke: %s" % [label, track.smooth.report()])
		. is_equal(0)
	)
	(
		suite
		. assert_int(track.limits.total())
		. override_failure_message("%s: glass or bed crossed: %s" % [label, track.limits.report()])
		. is_equal(0)
	)
	var left_at: int = -1
	for index: int in track.pos.size():
		if not overlapped.inside(track.pos[index]):
			left_at = index
			break
	(
		suite
		. assert_int(left_at)
		. override_failure_message(label + ": never left the item")
		. is_greater_equal(0)
	)
	for box: ItemRig.Box in boxes:
		var from: int = left_at if box == overlapped else 0
		var inside: int = ItemRig.samples_inside(track, box, from)
		(
			suite
			. assert_int(inside)
			. override_failure_message(
				(
					"%s: the centre was inside box %s for %d samples after the exemption"
					% [label, box.uid, inside]
				)
			)
			. is_equal(0)
		)
	var limit: float = bound
	if limit <= 0.0:
		limit = minf(overlapped.half.x, overlapped.half.y) + ItemRig.radius_h(member) + NEAR_SLACK_M
	(
		suite
		. assert_float(track.pos[0].distance_to(track.pos[end]))
		. override_failure_message("%s: the recovery target is not the nearest free point" % label)
		. is_less_equal(limit)
	)


## One stone placed over a hovering fish; the ease checks of ease_case run inside. Returns the track
## and what the free-water check of the catalog-wide suite needs.
static func placed(suite: GdUnitTestSuite, id: StringName, step: float) -> Dictionary:
	if not available(suite):
		return {}
	var probe: Rig.Setup = ItemRig.open_one(id, FISH_X, 0.02)
	if probe == null:
		(
			GdUnitTestSuite
			. assert_bool(false)
			. override_failure_message("the steering classes are missing")
			. is_true()
		)
		return {}
	var box: ItemRig.Box = ItemRig.water_box(
		"r1000001", ItemRig.STONE, FISH_X, 0.02, 0.0, probe.water_line
	)
	var none: Array[ItemRig.Box] = []
	var after_boxes: Array[ItemRig.Box] = [box]
	var track: ItemRig.Track = ease_case(
		suite, id, none, after_boxes, step, "%s placed at 1/%d" % [id, roundi(1.0 / step)]
	)
	return {
		"track": track,
		"boxes": after_boxes,
		"member": probe.members[0],
		"interior": probe.interior,
	}


# --- bodies of the reference suites that run per species ---


## The walk-in body of test_fish_items_gaps.gd for one species: sent into a gap of 0.8 x the need.
static func walk_in(suite: GdUnitTestSuite, id: StringName) -> void:
	var probe: Rig.Setup = ItemRig.open_one(id, 0.0, 0.0)
	if probe == null:
		(
			GdUnitTestSuite
			. assert_bool(false)
			. override_failure_message("the steering classes are missing")
			. is_true()
		)
		return
	var member: Rig.Member = probe.members[0]
	var gap: float = ItemRig.need(member) * NARROW
	var ends: Vector2 = channel_ends(probe)
	var setup: Rig.Setup = ItemRig.open_one(id, ends.x, 0.0)
	var boxes: Array[ItemRig.Box] = ItemRig.channel(gap, setup.water_line)
	var problem: String = gap_problem(setup, boxes, gap)
	suite.assert_str(problem).override_failure_message("fixture: " + problem).is_empty()
	ItemRig.apply(setup, boxes)
	var middle: Vector3 = Vector3(0.0, ItemRig.height_in_band(setup, member, 0.0, 0.0), 0.0)
	var track: ItemRig.Track = ItemRig.follow(setup, middle, WALK_IN_S)
	var run: Dictionary = {
		"track": track, "boxes": boxes, "member": member, "far": branch_half_length()
	}
	channel_check(suite, run, "walk-in " + str(id))
	expect_free_water(suite, run, "walk-in " + str(id))
	(
		GdUnitTestSuite
		. assert_bool(
			ItemRig.entered_gap(track, -branch_half_length(), branch_half_length(), gap / 2.0)
		)
		. override_failure_message("walk-in %s: the centre was in the gap" % id)
		. is_false()
	)


## The tall-box body of test_fish_items_avoid.gd for one species and one step.
static func tall_one(suite: GdUnitTestSuite, id: StringName, step: float) -> void:
	var probe: Rig.Setup = ItemRig.open_one(id, START_X, 0.0)
	if probe == null:
		(
			GdUnitTestSuite
			. assert_bool(false)
			. override_failure_message("the steering classes are missing")
			. is_true()
		)
		return
	var box: ItemRig.Box = ItemRig.water_box(
		"b1000001", ItemRig.STONE, 0.0, 0.0, 0.0, probe.water_line
	)
	tall_round(
		suite, id, box, ItemRig.obstacle_set([box]), step, "%s at 1/%d" % [id, roundi(1.0 / step)]
	)
