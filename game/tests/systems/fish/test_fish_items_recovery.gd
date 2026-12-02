extends GdUnitTestSuite
## #168 items placed over a fish (owner: developer; BA decisions Q9 of #35 and round 2 item 3b of
## #168; ADR 0016 section on the item-aware recovery target): when an item is placed, moved or
## rotated so that it overlaps a fish, the one #35 recovery ease starts in the step of the
## change and
## guides the fish out within 2 simulated seconds (recovery cap 6 x top speed, 0.3 s ramps, no
## velocity step, turn rate cap, pitch limit and hard limits kept, also while paused); the recovery
## target is the nearest free point whose straight escape path crosses no item except the one the
## fish overlapped; a pinned fish takes the free point as its new anchor. Test decisions: the change
## is FishSwimSim.set_obstacles (the call FishView makes for every item signal) and "in the step of
## the change" is recovering being true before the next step; the nearest-point bound is that the
## fish is at most (the smaller half size of the box + the horizontal radius + 2 cm) from the start
## when the ease ends; the exemption is the centre of the fish inside the overlapped box until it
## first leaves it, after that it never counts inside any box again; crossing any other box, the
## glass or the bed is a failure (the limit checker of #35 without the band); the sealed pocket, the
## fewest-items fallback and the 100-item layout are #171 and not tested here.

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const FishApi := preload("res://tests/helpers/fish_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")

const SLOW_STEP := 1.0 / 30.0
const FAST_STEP := 1.0 / 144.0
const FISH_X := 0.12
const NEAR_SLACK_M := 0.02
const AFTER_S := 20.0


func _available() -> bool:
	assert_bool(ItemApi.available()).override_failure_message(ItemApi.missing_message()).is_true()
	return ItemApi.available()


## The index of the first sample after the ease (the first not recovering after a recovering one).
func _ease_end(track: ItemRig.Track) -> int:
	var started: bool = false
	for index: int in track.pos.size():
		if track.recovering[index] == 1:
			started = true
		elif started:
			return index
	return track.pos.size() - 1


## Applies `before`, then `after` to a hovering fish at (x, z) and records the ease. Checks every
## rule of the criterion; `bound` is the nearest-point distance allowed (0 for the default).
func _ease_case(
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
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return null
	var member: Rig.Member = setup.members[0]
	var start: Vector3 = Api.vector(Rig.state_of(setup, member.uid), "position")
	if not before_boxes.is_empty():
		ItemRig.apply(setup, before_boxes)
	var overlapped: ItemRig.Box = null
	for box: ItemRig.Box in after_boxes:
		if box.inside(start):
			overlapped = box
	assert_object(overlapped).override_failure_message("fixture: no box on the fish").is_not_null()
	if overlapped == null:
		return null
	if paused:
		setup.sim.call("set_paused", true)
	ItemApi.set_obstacles(setup.sim, ItemRig.obstacle_set(after_boxes))
	var state: Object = Rig.state_of(setup, member.uid)
	(
		assert_bool(Api.flag(state, "recovering"))
		. override_failure_message(label + ": the ease did not start in the step of the change")
		. is_true()
	)
	var track: ItemRig.Track = ItemRig.record(setup, ItemRig.EASE_LIMIT_S + step, step)
	_check_ease(track, after_boxes, overlapped, member, label, bound)
	return track


func _check_ease(
	track: ItemRig.Track,
	boxes: Array[ItemRig.Box],
	overlapped: ItemRig.Box,
	member: Rig.Member,
	label: String,
	bound: float
) -> void:
	var problems: String = ItemRig.ease_problems(track)
	assert_str(problems).override_failure_message("%s: %s" % [label, problems]).is_empty()
	var end: int = _ease_end(track)
	(
		assert_int(track.recovering[track.pos.size() - 1])
		. override_failure_message(label + ": still recovering after 2 s")
		. is_equal(0)
	)
	(
		assert_int(track.smooth.total())
		. override_failure_message("%s: a cap broke: %s" % [label, track.smooth.report()])
		. is_equal(0)
	)
	(
		assert_int(track.limits.total())
		. override_failure_message("%s: glass or bed crossed: %s" % [label, track.limits.report()])
		. is_equal(0)
	)
	var left_at: int = -1
	for index: int in track.pos.size():
		if not overlapped.inside(track.pos[index]):
			left_at = index
			break
	assert_int(left_at).override_failure_message(label + ": never left the item").is_greater_equal(
		0
	)
	for box: ItemRig.Box in boxes:
		var from: int = left_at if box == overlapped else 0
		var inside: int = ItemRig.samples_inside(track, box, from)
		(
			assert_int(inside)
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
		assert_float(track.pos[0].distance_to(track.pos[end]))
		. override_failure_message("%s: the recovery target is not the nearest free point" % label)
		. is_less_equal(limit)
	)


func _placed(id: StringName, step: float) -> void:
	if not _available():
		return
	var probe: Rig.Setup = ItemRig.open_one(id, FISH_X, 0.02)
	if probe == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return
	var box: ItemRig.Box = ItemRig.water_box(
		"r1000001", ItemRig.STONE, FISH_X, 0.02, 0.0, probe.water_line
	)
	var none: Array[ItemRig.Box] = []
	var after_boxes: Array[ItemRig.Box] = [box]
	_ease_case(id, none, after_boxes, step, "%s placed at 1/%d" % [id, roundi(1.0 / step)])


func test_168_an_item_placed_over_a_neon_tetra_starts_the_ease_and_guides_it_out_at_1_60() -> void:
	_placed(FishApi.NEON, Rig.STEP)


func test_168_an_item_placed_over_an_angelfish_starts_the_ease_and_guides_it_out_at_1_60() -> void:
	_placed(FishApi.ANGEL, Rig.STEP)


func test_168_an_item_placed_over_a_corydoras_starts_the_ease_and_guides_it_out_at_1_60() -> void:
	_placed(FishApi.CORY, Rig.STEP)


func test_168_an_item_placed_over_every_species_is_handled_at_1_30() -> void:
	for id: StringName in FishApi.IDS:
		_placed(id, SLOW_STEP)


func test_168_an_item_placed_over_every_species_is_handled_at_1_144() -> void:
	for id: StringName in FishApi.IDS:
		_placed(id, FAST_STEP)


func test_168_an_item_moved_onto_a_fish_starts_the_ease() -> void:
	if not _available():
		return
	for id: StringName in FishApi.IDS:
		var probe: Rig.Setup = ItemRig.open_one(id, FISH_X, 0.0)
		if probe == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var wl: float = probe.water_line
		var away: Array[ItemRig.Box] = [
			ItemRig.water_box("r2000001", ItemRig.BRANCH, FISH_X, 0.10, 0.0, wl)
		]
		var onto: Array[ItemRig.Box] = [
			ItemRig.water_box("r2000001", ItemRig.BRANCH, FISH_X, 0.0, 0.0, wl)
		]
		_ease_case(id, away, onto, Rig.STEP, "%s moved" % id, false, Vector2(FISH_X, 0.0))


func test_168_an_item_turned_onto_a_fish_starts_the_ease() -> void:
	if not _available():
		return
	for id: StringName in FishApi.IDS:
		var probe: Rig.Setup = ItemRig.open_one(id, FISH_X, 0.0)
		if probe == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var wl: float = probe.water_line
		var flat: Array[ItemRig.Box] = [
			ItemRig.water_box("r3000001", ItemRig.BRANCH, FISH_X, 0.10, 0.0, wl)
		]
		var turned: Array[ItemRig.Box] = [
			ItemRig.water_box("r3000001", ItemRig.BRANCH, FISH_X, 0.10, PI / 2.0, wl)
		]
		_ease_case(id, flat, turned, Rig.STEP, "%s turned" % id, false, Vector2(FISH_X, 0.0))


func test_168_the_ease_also_runs_while_the_fish_are_paused() -> void:
	if not _available():
		return
	for id: StringName in FishApi.IDS:
		var probe: Rig.Setup = ItemRig.open_one(id, FISH_X, 0.02)
		if probe == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var box: ItemRig.Box = ItemRig.water_box(
			"r4000001", ItemRig.STONE, FISH_X, 0.02, 0.0, probe.water_line
		)
		var none: Array[ItemRig.Box] = []
		var after_boxes: Array[ItemRig.Box] = [box]
		_ease_case(id, none, after_boxes, Rig.STEP, "%s paused" % id, true)


func test_168_a_distance_of_almost_half_a_metre_to_the_recovery_target_still_takes_under_2_s(
) -> void:
	if not _available():
		return
	var probe: Rig.Setup = ItemRig.open_one(FishApi.NEON, 0.0, 0.0)
	if probe == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return
	var wide: ItemRig.Box = ItemRig.slab(
		"r5000001", Vector2(-0.45, -0.2), Vector2(0.45, 0.2), probe.water_line
	)
	var member: Rig.Member = probe.members[0]
	var none: Array[ItemRig.Box] = []
	var after_boxes: Array[ItemRig.Box] = [wide]
	var limit: float = 0.45 + ItemRig.radius_h(member) + NEAR_SLACK_M
	_ease_case(
		FishApi.NEON, none, after_boxes, Rig.STEP, "wide box", false, Vector2(0.0, 0.0), limit
	)


func test_168_the_recovery_path_never_crosses_a_second_item() -> void:
	if not _available():
		return
	for id: StringName in FishApi.IDS:
		var probe: Rig.Setup = ItemRig.open_one(id, 0.0, 0.03)
		if probe == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var wl: float = probe.water_line
		var first: ItemRig.Box = ItemRig.slab(
			"r6000001", Vector2(-0.10, -0.04), Vector2(0.10, 0.04), wl
		)
		var second: ItemRig.Box = ItemRig.slab(
			"r6000002", Vector2(-0.10, 0.04), Vector2(0.10, 0.08), wl
		)
		var none: Array[ItemRig.Box] = []
		var after_boxes: Array[ItemRig.Box] = [first, second]
		var track: ItemRig.Track = _ease_case(
			id,
			none,
			after_boxes,
			Rig.STEP,
			"%s between two boxes" % id,
			false,
			Vector2(0.0, 0.03),
			0.2
		)
		if track == null:
			return
		(
			assert_int(ItemRig.samples_inside(track, second))
			. override_failure_message("%s: the fish was pushed through the second item" % id)
			. is_equal(0)
		)
		var end: Vector3 = track.last()
		(
			assert_bool(first.inside(end) or second.inside(end))
			. override_failure_message("%s ended inside an item at %s" % [id, end])
			. is_false()
		)


func test_168_a_pinned_fish_under_a_new_item_is_eased_to_the_nearest_free_point_which_is_its_anchor(
) -> void:
	if not _available():
		return
	var uid: String = Rig.uids(1)[0]
	var setup: Rig.Setup = Rig.open(Rig.SMALL, [Rig.pinned_entry(uid)])
	if setup == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return
	var state: Object = Rig.state_of(setup, uid)
	assert_bool(Api.flag(state, "pinned")).override_failure_message("fixture: not pinned").is_true()
	var start: Vector3 = Api.vector(state, "position")
	var box: ItemRig.Box = ItemRig.slab(
		"r7000001",
		Vector2(start.x - 0.01, start.z - 0.01),
		Vector2(start.x + 0.01, start.z + 0.01),
		setup.water_line
	)
	assert_bool(box.inside(start)).override_failure_message("fixture: no box on the fish").is_true()
	ItemRig.apply(setup, [box])
	assert_bool(Api.flag(Rig.state_of(setup, uid), "recovering")).is_true()
	var track: ItemRig.Track = ItemRig.record(setup, ItemRig.EASE_LIMIT_S + Rig.STEP)
	var problems: String = ItemRig.ease_problems(track)
	assert_str(problems).override_failure_message(problems).is_empty()
	assert_int(track.smooth.total()).override_failure_message(track.smooth.report()).is_equal(0)
	assert_int(track.limits.total()).override_failure_message(track.limits.report()).is_equal(0)
	var after_track: ItemRig.Track = ItemRig.record(setup, AFTER_S)
	var boxes: Array[ItemRig.Box] = [box]
	(
		assert_float(ItemRig.inside_run(after_track, boxes))
		. override_failure_message("the pinned fish drifted back into the item")
		. is_less_equal(ItemRig.INSIDE_LIMIT_S)
	)
	assert_bool(box.inside(after_track.last())).is_false()
	assert_bool(Api.flag(Rig.state_of(setup, uid), "pinned")).is_true()
	assert_float(Api.number(Rig.state_of(setup, uid), "low_speed_time")).is_equal(0.0)


func test_168_a_fish_that_is_not_under_a_new_item_starts_no_ease() -> void:
	if not _available():
		return
	for id: StringName in FishApi.IDS:
		var probe: Rig.Setup = ItemRig.open_one(id, FISH_X, 0.0)
		if probe == null:
			(
				assert_bool(false)
				. override_failure_message("the steering classes are missing")
				. is_true()
			)
			return
		var box: ItemRig.Box = ItemRig.water_box(
			"r8000001", ItemRig.STONE, -0.3, 0.0, 0.0, probe.water_line
		)
		ItemRig.apply(probe, [box])
		var state: Object = Rig.state_of(probe, probe.members[0].uid)
		(
			assert_bool(Api.flag(state, "recovering"))
			. override_failure_message("%s: an item elsewhere started an ease" % id)
			. is_false()
		)
		var track: ItemRig.Track = ItemRig.record(probe, 5.0)
		var eased: int = 0
		for flag: int in track.recovering:
			eased += flag
		assert_int(eased).is_equal(0)
