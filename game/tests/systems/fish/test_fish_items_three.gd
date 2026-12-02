extends GdUnitTestSuite
## #168 an open gap next to a closed one (ADR 0016 Amendment 3, rule 5, the ray test): three
## water-line amphora footprints, A-B open and B-C narrower than the need. A fish heading at the B-C
## gap never enters it.

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const FishApi := preload("res://tests/helpers/fish_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")

const TURN_BACK_S := 60.0
const GLASS_GAP := 0.02
const NARROW := 0.8
const WIDE := 1.25
const AMPHORA_HALF_LENGTH_M := 0.045
const FAR_M := 0.30


func _present() -> bool:
	assert_bool(ItemApi.available()).override_failure_message(ItemApi.missing_message()).is_true()
	return ItemApi.available()


func _angel_gap(factor: float) -> float:
	var member: Rig.Member = Rig.member_of(FishApi.ANGEL, Rig.uids(1)[0])
	return ItemRig.need(member) * factor if member != null else -1.0


func _ends(setup: Rig.Setup) -> Vector2:
	var limit: float = 0.5 - float(setup.members[0].extents.get("horizontal_radius_m")) - GLASS_GAP
	var reach: float = AMPHORA_HALF_LENGTH_M + FAR_M
	return Vector2(-minf(reach, limit), minf(reach, limit))


func _arrival_of(track: ItemRig.Track, target: Vector3, member: Rig.Member) -> int:
	var arrival: float = ItemApi.tuning_number(Api.tuning(), "detour_radius_bl") * member.length_m
	return ItemRig.arrival_index(track, target, arrival)


## Three water-line amphora footprints side by side along z: A-B is an open gap (1.25 x the need),
## B-C is narrower than the need (0.8 x). An angelfish sent along the axis of the B-C gap never
## enters it, is never inside a box, reaches the target (through the open A-B gap or round C) and
## is not stalled: the open gap next door must not make the fish treat the closed one as open.
func test_168_a_fish_heading_at_the_closed_gap_of_three_items_never_enters_it() -> void:
	if not _present():
		return
	var probe: Rig.Setup = ItemRig.open_one(FishApi.ANGEL, 0.0, 0.0)
	if probe == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return
	var depth: float = ItemRig.footprint_cm(ItemRig.AMPHORA).z / 200.0
	var open_gap: float = _angel_gap(WIDE)
	var closed_gap: float = _angel_gap(NARROW)
	var z_a: float = -(depth + open_gap + depth)
	var z_c: float = depth + closed_gap + depth
	var axis_z: float = depth + closed_gap / 2.0
	var ends: Vector2 = _ends(probe)
	var setup: Rig.Setup = ItemRig.open_one(FishApi.ANGEL, ends.x, axis_z)
	var member: Rig.Member = setup.members[0]
	var boxes: Array[ItemRig.Box] = []
	var obstacles: Array = []
	for z: float in [z_a, 0.0, z_c]:
		var box: ItemRig.Box = ItemRig.water_box(
			"d40000%02d" % boxes.size(), ItemRig.AMPHORA, 0.0, z, 0.0, setup.water_line
		)
		var problem: String = ItemRig.tall_problem(setup, member, box, 0.0, z)
		assert_str(problem).override_failure_message("fixture: " + problem).is_empty()
		boxes.append(box)
		obstacles.append(box.obstacle())
	ItemApi.set_obstacles(setup.sim, ItemApi.set_of(obstacles))
	var target: Vector3 = Vector3(
		ends.y, ItemRig.height_in_band(setup, member, ends.y, axis_z), axis_z
	)
	var track: ItemRig.Track = ItemRig.follow(setup, target, TURN_BACK_S)
	var entered: int = 0
	for point: Vector3 in track.pos:
		if (
			absf(point.x) < AMPHORA_HALF_LENGTH_M
			and absf(point.z - axis_z) < closed_gap / 2.0
			and point.y < boxes[1].top
		):
			entered += 1
	(
		assert_int(entered)
		. override_failure_message(
			"three items: the fish entered the closed gap %d steps" % entered
		)
		. is_equal(0)
	)
	(
		assert_float(ItemRig.inside_run(track, boxes))
		. override_failure_message("three items: the centre was inside a box")
		. is_less_equal(0.0)
	)
	var arrived: int = _arrival_of(track, target, member)
	(
		assert_int(arrived)
		. override_failure_message("three items: never reached the target")
		. is_greater_equal(0)
	)
	(
		assert_float(ItemRig.slow_streak(track, arrived))
		. override_failure_message("three items: slow for more than 6 s before arriving")
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)
	assert_int(track.smooth.total()).override_failure_message(track.smooth.report()).is_equal(0)
