extends GdUnitTestSuite
## #168 the crossing commitment of ADR 0016 Amendment 2 (owner: developer), read through the
## FishSwimSim.is_crossing(uid, item_uid) seam: a fish commits to a low item on its heading before
## it reaches it, is committed in every step over the footprint, keeps the commitment for
## item_cross_hold_s after it has left the grown footprint and then releases it; a fish that cannot
## climb in the room it has never commits; a commitment that is dropped before the footprint (an
## abort) is a refusal that lasts item_cross_hold_s.

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const FishApi := preload("res://tests/helpers/fish_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const Scenes := preload("res://tests/helpers/fish_item_scenes.gd")
const Factory := preload("res://tests/helpers/factory.gd")

const STONE_UID := "b2000001"
const RUN_S := 20.0
const START_X := -0.2
const TARGET_X := 0.2


func _ready_or_fail() -> bool:
	var present: bool = ItemApi.available() and ItemApi.declares(ItemApi.SIM_PATH, "is_crossing")
	(
		assert_bool(present)
		. override_failure_message("FishSwimSim.is_crossing(uid, item_uid) is missing (ADR 0016)")
		. is_true()
	)
	return present


## The tetra at half its band sent over the stone at the origin; records the position and the
## commitment in every step.
func _stone_run(step: float) -> Dictionary:
	var setup: Rig.Setup = ItemRig.open_one(FishApi.NEON, START_X, 0.0, 0.5)
	var member: Rig.Member = setup.members[0]
	var stone: PlacedItem = Factory.item(STONE_UID, ItemRig.STONE, Vector3.ZERO, 0.0, 1.0)
	var box: ItemRig.Box = ItemRig.item_box(stone, setup.surface)
	var definition: ItemDefinition = ItemRig.catalog().get_definition(ItemRig.STONE)
	var made: Object = ItemApi.from_item(stone, definition, float(setup.surface.call(0.0, 0.0)))
	ItemApi.set_obstacles(setup.sim, ItemApi.set_of([made]))
	var high: float = ItemRig.height_in_band(setup, member, TARGET_X, 0.0)
	setup.sim.call("set_override", member.uid, Vector3(TARGET_X, high, 0.0))
	var obs: Rig.Observer = Rig.Observer.new(setup)
	var points: PackedVector3Array = PackedVector3Array()
	var flags: PackedByteArray = PackedByteArray()
	for _index: int in roundi(RUN_S / step) + 1:
		obs.read()
		points.append(obs.position[0])
		flags.append(1 if ItemApi.crossing(setup.sim, member.uid, STONE_UID) else 0)
		setup.sim.call("step", step)
	return {"points": points, "flags": flags, "box": box, "member": member}


func _gate(member: Rig.Member) -> float:
	return ItemRig.radius_h(member) * ItemApi.tuning_number(Api.tuning(), "item_gate_ratio")


func _hold() -> float:
	return ItemApi.tuning_number(Api.tuning(), "item_cross_hold_s")


func _commit_case(step: float) -> void:
	if not _ready_or_fail():
		return
	var run: Dictionary = _stone_run(step)
	var points: PackedVector3Array = run["points"]
	var flags: PackedByteArray = run["flags"]
	var box: ItemRig.Box = run["box"]
	var member: Rig.Member = run["member"]
	var label: String = "at 1/%d" % roundi(1.0 / step)
	assert_int(flags[0]).override_failure_message("committed far away " + label).is_equal(0)
	var first: int = flags.find(1)
	assert_int(first).override_failure_message("never committed " + label).is_greater(-1)
	if first < 0:
		return
	(
		assert_float(box.plan_distance(points[first].x, points[first].z))
		. override_failure_message("a fish on its heading commits before the item " + label)
		. is_greater(0.0)
	)
	for index: int in points.size():
		if box.plan_distance(points[index].x, points[index].z) > 0.0 or points[index].y < box.top:
			continue
		(
			assert_int(flags[index])
			. override_failure_message(
				"not committed over the footprint, step %d %s" % [index, label]
			)
			. is_equal(1)
		)
	var exit: int = -1
	for index: int in points.size():
		if box.plan_distance(points[index].x, points[index].z) <= _gate(member):
			exit = index
	assert_int(exit).is_greater(-1)
	var held: int = exit + roundi(0.5 * _hold() / step)
	var released: int = exit + roundi((_hold() + 0.2) / step)
	assert_bool(released < points.size()).is_true()
	if released >= points.size():
		return
	(
		assert_int(flags[held])
		. override_failure_message(
			"the commitment is kept for the hold time after the item " + label
		)
		. is_equal(1)
	)
	(
		assert_int(flags[released])
		. override_failure_message("the commitment is released after the hold time " + label)
		. is_equal(0)
	)


func test_168_a_fish_commits_before_a_low_item_and_releases_it_1_s_after_leaving_at_1_60() -> void:
	_commit_case(Rig.STEP)


func test_168_a_fish_commits_before_a_low_item_and_releases_it_1_s_after_leaving_at_1_30() -> void:
	_commit_case(1.0 / 30.0)


func test_168_a_fish_commits_before_a_low_item_and_releases_it_1_s_after_leaving_at_1_144() -> void:
	_commit_case(1.0 / 144.0)


func test_168_a_fish_that_cannot_climb_in_the_room_it_has_never_commits() -> void:
	if not _ready_or_fail():
		return
	var made: Dictionary = Scenes.too_close(Rig.STEP)
	assert_bool(bool(made.get("ok", false))).is_true()
	if not bool(made.get("ok", false)):
		return
	var box: ItemRig.Box = made["box"]
	var member: Rig.Member = made["track"].member
	var start_x: float = float(made["start_x"])
	var setup: Rig.Setup = ItemRig.open_one(FishApi.NEON, start_x, 0.0, 0.0)
	var boxes: Array[ItemRig.Box] = [box]
	ItemRig.apply(setup, boxes)
	var high: float = ItemRig.height_in_band(setup, member, 0.0, 0.0)
	setup.sim.call("set_override", member.uid, Vector3(-start_x, high, 0.0))
	var committed: int = 0
	for _index: int in roundi(Scenes.PASS_RUN_S / Rig.STEP):
		setup.sim.call("step", Rig.STEP)
		if ItemApi.crossing(setup.sim, member.uid, box.uid):
			committed += 1
	(
		assert_int(committed)
		. override_failure_message("committed to a box it cannot climb to, %d steps" % committed)
		. is_equal(0)
	)


func test_168_a_dropped_commitment_is_a_refusal_that_lasts_item_cross_hold_s() -> void:
	if not _ready_or_fail():
		return
	# A fish low in its band and a box whose crossing line is above it, started at the distance
	# where the planned climb (0.6 of the pitch limit) barely reaches the line: it commits at first
	# and may drop the commitment when the speed it gains lengthens the lag. A drop before the
	# footprint must not be followed by a new commitment for the hold time.
	var probe: Rig.Setup = ItemRig.open_one(FishApi.NEON, 0.0, 0.0, 0.0)
	var member: Rig.Member = probe.members[0]
	var low: float = ItemRig.band_low(probe, member, 0.0, 0.0)
	var high: float = ItemRig.band_top(probe, member, 0.0, 0.0)
	var top: float = low + 0.4 * (high - low) - ItemRig.radius_v(member)
	var size: Vector3 = ItemRig.footprint_cm(ItemRig.STONE)
	var box: ItemRig.Box = ItemRig.Box.new(
		"b6000001", Vector2.ZERO, Vector2(size.x / 200.0, size.z / 200.0), 0.0, top
	)
	var fraction: float = ItemApi.tuning_number(Api.tuning(), "item_cross_pitch_fraction")
	var need: float = top + ItemRig.radius_v(member) - low
	var run: float = 1.02 * need / tan(fraction * member.pitch_cap)
	var start_x: float = -(box.half.x + _gate(member) + run)
	var setup: Rig.Setup = ItemRig.open_one(FishApi.NEON, start_x, 0.0, 0.0)
	var boxes: Array[ItemRig.Box] = [box]
	ItemRig.apply(setup, boxes)
	setup.sim.call("set_override", member.uid, Vector3(-start_x, low, 0.0))
	var flags: PackedByteArray = PackedByteArray()
	var points: PackedVector3Array = PackedVector3Array()
	var obs: Rig.Observer = Rig.Observer.new(setup)
	for _index: int in roundi(Scenes.PASS_RUN_S / Rig.STEP):
		setup.sim.call("step", Rig.STEP)
		obs.read()
		points.append(obs.position[0])
		flags.append(1 if ItemApi.crossing(setup.sim, member.uid, box.uid) else 0)
	var hold_steps: int = roundi(_hold() / Rig.STEP)
	for index: int in range(1, flags.size()):
		var dropped: bool = flags[index - 1] == 1 and flags[index] == 0
		if not dropped or box.plan_distance(points[index].x, points[index].z) <= _gate(member):
			continue
		for later: int in range(index, mini(index + hold_steps - 1, flags.size())):
			(
				assert_int(flags[later])
				. override_failure_message(
					"committed again %d steps after a drop" % (later - index)
				)
				. is_equal(0)
			)
