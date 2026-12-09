extends GdUnitTestSuite
## #168 FishSwimRoute (ADR 0016 Amendment 4, owner: developer; tester list 1 and 4): the pure route
## planner FishSwimRoute.plan(world, params, tuning, mask, from, to, out) -> bool, tested on its
## own,
## in the plan view, with test-only water-line boxes that no species may pass over. The oracle that
## says "this leg is clear" is the independent one of fish_route_rig.gd (a footprint grown by the
## item radius times item_gate_ratio on every side, square corners), never the production geometry.
##
## Where the ADR is ambiguous: "goal in sight: empty route" (tester list) against "`out` gets the
## waypoints, with `to` last" (decision 1). The tests accept both for a straight route (no waypoint
## at all, or the goal alone) and count only the waypoints before the goal as corners.

const FishApi := preload("res://tests/helpers/fish_api.gd")
const Api := preload("res://tests/helpers/fish_swim_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const RouteRig := preload("res://tests/helpers/fish_route_rig.gd")

const FROM := Vector2(-0.3, 0.0)
const TO := Vector2(0.3, 0.0)
## Tolerance of the expected corner positions (metres).
const CORNER_TOLERANCE := 1.0e-4
const BOX_HALF := Vector2(0.05, 0.03)
const BOX_OFFSET := 0.02
const NARROW := 0.8
const WIDE := 1.25
const TOO_LONG_RATIO := 1000.0


func _ready_for(fix: RouteRig.Fixture) -> bool:
	if not RouteRig.available():
		assert_bool(false).override_failure_message(RouteRig.missing_message()).is_true()
		return false
	if fix == null:
		assert_bool(false).override_failure_message(ItemApi.missing_message()).is_true()
		return false
	return true


func _margin(fix: RouteRig.Fixture) -> float:
	var ratio: float = ItemApi.tuning_number(fix.tuning, "item_route_margin_ratio")
	assert_float(ratio).override_failure_message("item_route_margin_ratio is missing").is_not_equal(
		ItemApi.MISSING_NUMBER
	)
	return fix.gate * (1.0 + ratio)


func _expect_clear(fix: RouteRig.Fixture, made: RouteRig.Planned, label: String) -> void:
	assert_bool(made.found).override_failure_message("%s: no route found" % label).is_true()
	assert_str(RouteRig.route_problem(fix, made)).override_failure_message(label).is_empty()
	assert_str(RouteRig.glass_problem(fix, made)).override_failure_message(label).is_empty()


func _expect_straight(made: RouteRig.Planned, label: String) -> void:
	assert_bool(made.found).override_failure_message("%s: no route found" % label).is_true()
	(
		assert_int(made.corners().size())
		. override_failure_message("%s: expected a straight route, got %s" % [label, made.raw])
		. is_equal(0)
	)
	(
		assert_bool(made.raw.size() <= 1)
		. override_failure_message("%s: more than the goal in %s" % [label, made.raw])
		. is_true()
	)


func _channel_fixture(id: StringName, factor: float) -> RouteRig.Fixture:
	var probe: RouteRig.Fixture = RouteRig.fixture(id, [])
	if probe == null:
		return null
	var gap: float = ItemRig.need(probe.member) * factor
	var boxes: Array[ItemRig.Box] = ItemRig.channel(gap, probe.setup.water_line)
	var fix: RouteRig.Fixture = RouteRig.fixture(id, boxes)
	if fix != null:
		# The route precondition (room beside the slabs) and the water-line height, from the model.
		assert_str(ItemRig.route_problem(fix.setup, fix.member, gap)).is_empty()
		(
			assert_int(fix.passable_count())
			. override_failure_message("the test slabs must be impassable for %s" % id)
			. is_equal(0)
		)
	return fix


func test_168_a_goal_in_sight_gives_an_empty_route() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		# A box beside the line, further away than the grown footprint.
		var probe: RouteRig.Fixture = RouteRig.fixture(id, [])
		if not _ready_for(probe):
			return
		var boxes: Array[ItemRig.Box] = [
			RouteRig.slab(probe.setup, "d1000001", Vector2(-0.05, 0.08), Vector2(0.05, 0.13))
		]
		var fix: RouteRig.Fixture = RouteRig.fixture(id, boxes)
		_expect_straight(RouteRig.plan(fix, FROM, TO), "%s, box beside the line" % id)


func test_168_an_empty_obstacle_set_gives_no_waypoints() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		var fix: RouteRig.Fixture = RouteRig.fixture(id, [])
		if not _ready_for(fix):
			return
		assert_int(fix.world.obstacles.size()).is_equal(0)
		_expect_straight(RouteRig.plan(fix, FROM, TO), "%s, no items" % id)


func test_168_an_item_the_species_may_swim_over_is_no_obstacle_for_the_route() -> void:
	var probe: RouteRig.Fixture = RouteRig.fixture(FishApi.NEON, [])
	if not _ready_for(probe):
		return
	var low: ItemRig.Box = ItemRig.Box.new(
		"d2000001", Vector2.ZERO, Vector2(0.05, 0.03), 0.0, 0.004
	)
	var fix: RouteRig.Fixture = RouteRig.fixture(FishApi.NEON, [low])
	(
		assert_int(fix.passable_count())
		. override_failure_message("fixture: a 4 mm box must be passable for the neon tetra")
		. is_equal(1)
	)
	_expect_straight(RouteRig.plan(fix, FROM, TO), "neon tetra, passable box on the line")


func _one_box(id: StringName, side: float) -> void:
	var probe: RouteRig.Fixture = RouteRig.fixture(id, [])
	if not _ready_for(probe):
		return
	# The box covers the line from -z side to +z side by `side`; the near edge is BOX_OFFSET away.
	var centre: Vector2 = Vector2(0.0, -side * BOX_OFFSET)
	var box: ItemRig.Box = ItemRig.Box.new(
		"d3000001", centre, BOX_HALF, 0.0, probe.setup.water_line
	)
	var fix: RouteRig.Fixture = RouteRig.fixture(id, [box])
	assert_int(fix.passable_count()).is_equal(0)
	var made: RouteRig.Planned = RouteRig.plan(fix, FROM, TO)
	var label: String = "%s, box on the %s side of the line" % [id, "-z" if side > 0.0 else "+z"]
	_expect_clear(fix, made, label)
	var grow: float = _margin(fix)
	var corners: PackedVector2Array = made.corners()
	(
		assert_int(corners.size())
		. override_failure_message("%s: want two corners, got %s" % [label, made.raw])
		. is_equal(2)
	)
	if corners.size() != 2:
		return
	# The shorter way round is on the side the box sticks out less: +z of a box centred at -z.
	var corner_z: float = centre.y + side * (BOX_HALF.y + grow)
	var expected: PackedVector2Array = PackedVector2Array(
		[Vector2(-(BOX_HALF.x + grow), corner_z), Vector2(BOX_HALF.x + grow, corner_z)]
	)
	for index: int in 2:
		(
			assert_vector(corners[index])
			. override_failure_message(
				"%s: corner %d is %s, want %s" % [label, index, corners[index], expected[index]]
			)
			. is_equal_approx(expected[index], Vector2(CORNER_TOLERANCE, CORNER_TOLERANCE))
		)


func test_168_one_box_in_the_way_gives_two_corners_on_the_shorter_side() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		_one_box(id, 1.0)
		_one_box(id, -1.0)


func test_168_two_boxes_with_a_gap_of_0_8_x_the_need_are_never_crossed() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		var fix: RouteRig.Fixture = _channel_fixture(id, NARROW)
		if not _ready_for(fix):
			return
		var made: RouteRig.Planned = RouteRig.plan(fix, FROM, TO)
		_expect_clear(fix, made, "%s, gap 0.8 x need" % id)
		(
			assert_int(made.corners().size())
			. override_failure_message(
				"%s: a closed gap must give a way round, got %s" % [id, made.raw]
			)
			. is_greater(0)
		)


func test_168_two_boxes_with_a_gap_of_1_25_x_the_need_give_a_straight_route() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		var fix: RouteRig.Fixture = _channel_fixture(id, WIDE)
		if not _ready_for(fix):
			return
		var made: RouteRig.Planned = RouteRig.plan(fix, FROM, TO)
		_expect_straight(made, "%s, gap 1.25 x need" % id)
		assert_str(RouteRig.route_problem(fix, made)).is_empty()


func _glass_case(id: StringName, side: float) -> void:
	var probe: RouteRig.Fixture = RouteRig.fixture(id, [])
	if not _ready_for(probe):
		return
	var glass_z: float = probe.setup.interior.z / 2.0
	# A box that touches the glass on the `side` and ends at z = 0 on the other side.
	var box: ItemRig.Box = RouteRig.slab(
		probe.setup,
		"d4000001",
		Vector2(-0.04, minf(0.0, side * glass_z)),
		Vector2(0.04, maxf(0.0, side * glass_z))
	)
	var fix: RouteRig.Fixture = RouteRig.fixture(id, [box])
	assert_int(fix.passable_count()).is_equal(0)
	var start: Vector2 = Vector2(FROM.x, side * 0.05)
	var goal: Vector2 = Vector2(TO.x, side * 0.05)
	var made: RouteRig.Planned = RouteRig.plan(fix, start, goal)
	var label: String = "%s, box touching the %s glass" % [id, "+z" if side > 0.0 else "-z"]
	_expect_clear(fix, made, label)
	for point: Vector2 in made.corners():
		(
			assert_bool(point.y * side <= 0.0)
			. override_failure_message(
				"%s: waypoint %s lies on the glass side of the box" % [label, point]
			)
			. is_true()
		)


func test_168_an_item_touching_the_glass_gives_no_route_on_the_glass_side() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		_glass_case(id, 1.0)
		_glass_case(id, -1.0)


func test_168_a_wall_of_items_from_glass_to_glass_gives_no_route() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		var probe: RouteRig.Fixture = RouteRig.fixture(id, [])
		if not _ready_for(probe):
			return
		var half: float = probe.setup.interior.z / 2.0
		var wall: ItemRig.Box = RouteRig.slab(
			probe.setup, "d5000001", Vector2(-0.01, -half), Vector2(0.01, half)
		)
		var fix: RouteRig.Fixture = RouteRig.fixture(id, [wall])
		(
			assert_bool(RouteRig.plan(fix, FROM, TO).found)
			. override_failure_message("%s: a wall from glass to glass must leave no route" % id)
			. is_false()
		)


func _pocket(fix_setup: Rig.Setup) -> Array[ItemRig.Box]:
	# A ring of four walls with overlapping corners: free space inside 14 cm square.
	var boxes: Array[ItemRig.Box] = [
		RouteRig.slab(fix_setup, "d6000001", Vector2(-0.09, -0.09), Vector2(0.09, -0.07)),
		RouteRig.slab(fix_setup, "d6000002", Vector2(-0.09, 0.07), Vector2(0.09, 0.09)),
		RouteRig.slab(fix_setup, "d6000003", Vector2(-0.09, -0.09), Vector2(-0.07, 0.09)),
		RouteRig.slab(fix_setup, "d6000004", Vector2(0.07, -0.09), Vector2(0.09, 0.09)),
	]
	return boxes


func test_168_a_sealed_pocket_gives_no_route_in_either_direction() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		var probe: RouteRig.Fixture = RouteRig.fixture(id, [])
		if not _ready_for(probe):
			return
		var fix: RouteRig.Fixture = RouteRig.fixture(id, _pocket(probe.setup))
		assert_int(fix.passable_count()).is_equal(0)
		# The goal inside is free space for every species (inner half side 7 cm, gate 2.3 cm at most).
		(
			assert_bool(RouteRig.plan(fix, FROM, Vector2.ZERO).found)
			. override_failure_message("%s: no route into a sealed pocket" % id)
			. is_false()
		)
		(
			assert_bool(RouteRig.plan(fix, Vector2.ZERO, TO).found)
			. override_failure_message("%s: no route out of a sealed pocket" % id)
			. is_false()
		)


## A wall from the glass up to z_top = glass_z - 2.5 m (m = gate x (1 + item_route_margin_ratio)),
## and a start and a goal just beside its two faces next to the glass: the way round is more than
## three times the straight distance, for every species (code-reviewer ruling: the geometry follows
## the species, a fixed wall height of 0.1 m left no way round for the angelfish).
func _long_way(id: StringName) -> void:
	var probe: RouteRig.Fixture = RouteRig.fixture(id, [])
	if not _ready_for(probe):
		return
	var m: float = _margin(probe)
	var wall_half: float = 0.005
	var z_top: float = probe.glass.y - 2.5 * m
	var wall: ItemRig.Box = RouteRig.slab(
		probe.setup,
		"d7000001",
		Vector2(-wall_half, -probe.setup.interior.z / 2.0),
		Vector2(wall_half, z_top)
	)
	var fix: RouteRig.Fixture = RouteRig.fixture(id, [wall])
	var side: float = wall_half + fix.gate + 0.01
	var start: Vector2 = Vector2(-side, -(fix.glass.y - m))
	var goal: Vector2 = Vector2(side, -(fix.glass.y - m))
	for point: Vector2 in [start, goal]:
		(
			assert_bool(absf(point.x) <= fix.glass.x and absf(point.y) <= fix.glass.y)
			. override_failure_message("%s: fixture, %s is outside the soft glass" % [id, point])
			. is_true()
		)
		(
			assert_bool(RouteRig.inside_grown(wall, point, fix.gate))
			. override_failure_message("%s: fixture, %s is inside the grown wall" % [id, point])
			. is_false()
		)
	var made: RouteRig.Planned = RouteRig.plan(fix, start, goal)
	(
		assert_bool(made.found)
		. override_failure_message(
			"%s: a way over %.0f x the straight distance must not be taken" % [id, 3.0]
		)
		. is_false()
	)
	# The same geometry with the ratio lifted has a route, so the refusal above is the ratio.
	var loose: FishSwimTuning = (
		Api.tuning_with({"item_route_max_ratio": TOO_LONG_RATIO}) as FishSwimTuning
	)
	var open: RouteRig.Planned = RouteRig.plan(fix, start, goal, loose)
	_expect_clear(fix, open, "%s, same wall, ratio lifted" % id)
	var ratio: float = open.length() / start.distance_to(goal)
	(
		assert_float(ratio)
		. override_failure_message(
			"fixture: the way round must be longer than item_route_max_ratio x the straight distance"
		)
		. is_greater(ItemApi.tuning_number(fix.tuning, "item_route_max_ratio"))
	)


func test_168_a_route_longer_than_the_maximum_ratio_is_not_taken() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		_long_way(id)


func test_168_the_same_route_comes_out_for_the_obstacles_in_reverse_order() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		var probe: RouteRig.Fixture = _channel_fixture(id, NARROW)
		if not _ready_for(probe):
			return
		var boxes: Array[ItemRig.Box] = probe.boxes.duplicate()
		boxes.append(
			RouteRig.slab(probe.setup, "d8000001", Vector2(0.2, 0.06), Vector2(0.25, 0.12))
		)
		var reversed: Array[ItemRig.Box] = boxes.duplicate()
		reversed.reverse()
		var forward: RouteRig.Planned = RouteRig.plan(RouteRig.fixture(id, boxes), FROM, TO)
		var backward: RouteRig.Planned = RouteRig.plan(RouteRig.fixture(id, reversed), FROM, TO)
		assert_bool(forward.found).override_failure_message("%s: no route" % id).is_true()
		assert_bool(backward.found).is_equal(forward.found)
		(
			assert_int(backward.raw.size())
			. override_failure_message(
				"%s: forward %s, reversed %s" % [id, forward.raw, backward.raw]
			)
			. is_equal(forward.raw.size())
		)
		for index: int in mini(forward.raw.size(), backward.raw.size()):
			(
				assert_vector(backward.raw[index])
				. override_failure_message(
					(
						"%s: waypoint %d differs, forward %s, reversed %s"
						% [id, index, forward.raw, backward.raw]
					)
				)
				. is_equal_approx(forward.raw[index], Vector2(RouteRig.EPS, RouteRig.EPS))
			)


func test_168_the_route_search_is_deterministic() -> void:
	var fix: RouteRig.Fixture = _channel_fixture(FishApi.ANGEL, NARROW)
	if not _ready_for(fix):
		return
	var first: RouteRig.Planned = RouteRig.plan(fix, FROM, TO)
	var second: RouteRig.Planned = RouteRig.plan(fix, FROM, TO)
	assert_array(Array(first.raw)).is_equal(Array(second.raw))
