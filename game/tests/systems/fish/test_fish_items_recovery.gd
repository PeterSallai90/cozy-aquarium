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
const Catalog := preload("res://tests/helpers/fish_item_catalog.gd")

const SLOW_STEP := 1.0 / 30.0
const FAST_STEP := 1.0 / 144.0
const FISH_X: float = Catalog.FISH_X
const NEAR_SLACK_M: float = Catalog.NEAR_SLACK_M
const AFTER_S := 20.0


func test_168_an_item_placed_over_a_neon_tetra_starts_the_ease_and_guides_it_out_at_1_60() -> void:
	Catalog.placed(self, FishApi.NEON, Rig.STEP)


func test_168_an_item_placed_over_an_angelfish_starts_the_ease_and_guides_it_out_at_1_60() -> void:
	Catalog.placed(self, FishApi.ANGEL, Rig.STEP)


func test_168_an_item_placed_over_a_corydoras_starts_the_ease_and_guides_it_out_at_1_60() -> void:
	Catalog.placed(self, FishApi.CORY, Rig.STEP)


func test_168_an_item_placed_over_every_species_is_handled_at_1_30() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		Catalog.placed(self, id, SLOW_STEP)


func test_168_an_item_placed_over_every_species_is_handled_at_1_144() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		Catalog.placed(self, id, FAST_STEP)


func test_168_an_item_moved_onto_a_fish_starts_the_ease() -> void:
	if not Catalog.available(self):
		return
	for id: StringName in ItemRig.REFERENCE_IDS:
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
		Catalog.ease_case(
			self, id, away, onto, Rig.STEP, "%s moved" % id, false, Vector2(FISH_X, 0.0)
		)


func test_168_an_item_turned_onto_a_fish_starts_the_ease() -> void:
	if not Catalog.available(self):
		return
	for id: StringName in ItemRig.REFERENCE_IDS:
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
		Catalog.ease_case(
			self, id, flat, turned, Rig.STEP, "%s turned" % id, false, Vector2(FISH_X, 0.0)
		)


func test_168_the_ease_also_runs_while_the_fish_are_paused() -> void:
	if not Catalog.available(self):
		return
	for id: StringName in ItemRig.REFERENCE_IDS:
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
		Catalog.ease_case(self, id, none, after_boxes, Rig.STEP, "%s paused" % id, true)


func test_168_a_distance_of_almost_half_a_metre_to_the_recovery_target_still_takes_under_2_s(
) -> void:
	if not Catalog.available(self):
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
	Catalog.ease_case(
		self, FishApi.NEON, none, after_boxes, Rig.STEP, "wide box", false, Vector2(0.0, 0.0), limit
	)


func test_168_the_recovery_path_never_crosses_a_second_item() -> void:
	if not Catalog.available(self):
		return
	for id: StringName in ItemRig.REFERENCE_IDS:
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
		var track: ItemRig.Track = Catalog.ease_case(
			self,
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
	if not Catalog.available(self):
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
	if not Catalog.available(self):
		return
	for id: StringName in ItemRig.REFERENCE_IDS:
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
