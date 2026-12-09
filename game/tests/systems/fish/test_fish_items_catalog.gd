extends GdUnitTestSuite
## #168 catalog-wide item avoidance (owner decision 2026-12-09, ADR 0016 Amendment 5): every
## species of the fish catalog, enumerated from the FishCatalog loader at test time and never from a
## typed list, runs the cheap generic cases of the avoiding criteria. A species added to the catalog
## (the four of #181 and any after) is covered with no edit of this file. The long runs (10 minutes,
## 100 items, long-run cruise bound) stay on the three reference species in the other suites.
##
## Cases, one test function each, all at 1/60 s, every failure message names the species id:
## - the static 10-item run (seed 4242, no change script, 30 s settling plus 120 s, at most
##   Catalog.MAX_GROUP fish): no centre inside an item box for more than 0.25 s in one go, the #35
##   smoothness caps hold; the connected-start preconditions are those of the reference runs and a
##   species they cannot be met for fails by id, never skipped and never relaxed;
## - the tall water-line box is gone round (never over, never through);
## - an item dropped onto a fish: the recovery ease of #35 in 2 s, the free water at the end;
## - the gap channel at 1.25 x the need passes (the far end of the 28 cm channel is the pass line)
##   and at 0.8 x the need turns back, goes round and, driven in, ends in free water within 10 s;
## - bottom dwellers cannot pass over any catalog item of scale 0.2 or more.
## The check bodies are the ones of the reference suites (fish_item_catalog.gd). The need and the
## radii come from the shipped tuning resource through the same oracle as the reference tests
## (FishItemRig.radius_h, radius_v, need) and are checked against the production steering params.
## The budget of all cases together is 90 s of wall-clock time (acceptance criteria, plan
## section 6).

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const FishApi := preload("res://tests/helpers/fish_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const Runs := preload("res://tests/helpers/fish_item_runs.gd")
const Catalog := preload("res://tests/helpers/fish_item_catalog.gd")
const Factory := preload("res://tests/helpers/factory.gd")

const STATIC_S := 120.0
const BOTTOM_SCALES: Array[float] = [Catalog.SMALLEST_SCALE, 0.5, 1.0]
const BOTTOM_SPOTS: Array[Vector2] = [
	Vector2(-0.4, 0.0),
	Vector2(0.0, 0.0),
	Vector2(0.4, 0.0),
	Vector2(0.0, 0.15),
	Vector2(0.0, -0.15)
]


## The species of the catalog; the zero-species guard is asserted first by every case.
func _ids() -> Array[StringName]:
	var problem: String = Catalog.enumeration_problem()
	assert_str(problem).override_failure_message(problem).is_empty()
	if problem != "":
		return []
	return Catalog.species_ids()


## One member of `id` with the radii asserted against the production steering params.
func _member(id: StringName) -> Rig.Member:
	var member: Rig.Member = Rig.member_of(id, Rig.uids(1)[0])
	if member == null:
		(
			assert_bool(false)
			. override_failure_message("%s: the member could not be built" % id)
			. is_true()
		)
		return null
	var horizontal: Variant = member.params.get("item_radius_m")
	var vertical: Variant = member.params.get("item_radius_v_m")
	(
		assert_bool(horizontal != null and vertical != null)
		. override_failure_message("%s: FishSwimParams has no item radii" % id)
		. is_true()
	)
	if horizontal == null or vertical == null:
		return member
	(
		assert_float(float(horizontal))
		. override_failure_message("%s: item_radius_m is not the ratio x adult length" % id)
		. is_equal_approx(ItemRig.radius_h(member), 1e-9)
	)
	(
		assert_float(float(vertical))
		. override_failure_message("%s: item_radius_v_m is not the ratio x adult length" % id)
		. is_equal_approx(ItemRig.radius_v(member), 1e-9)
	)
	return member


func test_168_catalog_the_enumeration_finds_species_and_skips_none() -> void:
	var problem: String = Catalog.enumeration_problem()
	assert_str(problem).override_failure_message(problem).is_empty()
	assert_int(Catalog.species_ids().size()).is_greater(0)


func test_168_catalog_the_group_is_the_min_group_size_but_at_most_4() -> void:
	for id: StringName in _ids():
		var minimum: int = int(FishApi.field(id, "min_group_size", 0))
		var size: int = Catalog.group_size(id)
		(
			assert_int(size)
			. override_failure_message("%s: group %d, min_group_size %d" % [id, size, minimum])
			. is_equal(clampi(minimum, 1, Catalog.MAX_GROUP))
		)
		assert_int(size).override_failure_message("%s: group above the maximum" % id).is_less_equal(
			Catalog.MAX_GROUP
		)


func test_168_catalog_every_species_keeps_out_of_the_items_in_the_static_10_item_run() -> void:
	for id: StringName in _ids():
		_member(id)
		var run: Dictionary = Runs.static_run(
			id, Runs.SETTLE_S + STATIC_S, Rig.STEP, Catalog.group_size(id)
		)
		(
			assert_bool(bool(run.get("ok", false)))
			. override_failure_message(
				"%s: the run could not start: %s" % [id, run.get("fixture", "")]
			)
			. is_true()
		)
		if not bool(run.get("ok", false)):
			continue
		assert_int(int(run["count"])).override_failure_message("%s: fish in the run" % id).is_equal(
			Catalog.group_size(id)
		)
		(
			assert_int(int(run["items"]))
			. override_failure_message("%s: items in the layout" % id)
			. is_greater_equal(Runs.MIN_ITEMS)
		)
		var longest: PackedFloat64Array = run["longest_inside"]
		for fish: int in longest.size():
			(
				assert_float(longest[fish])
				. override_failure_message(
					(
						"%s: fish %d was inside an item for %.2f s in one go"
						% [id, fish, longest[fish]]
					)
				)
				. is_less_equal(ItemRig.INSIDE_LIMIT_S)
			)
		var smooth: Rig.Smooth = run["smooth"]
		(
			assert_int(smooth.total())
			. override_failure_message("%s: a smoothness cap broke: %s" % [id, smooth.report()])
			. is_equal(0)
		)


func test_168_catalog_every_species_goes_round_the_tall_box() -> void:
	for id: StringName in _ids():
		_member(id)
		Catalog.tall_one(self, id, Rig.STEP)


func test_168_catalog_an_item_dropped_onto_every_species_ends_in_free_water_within_2_s() -> void:
	for id: StringName in _ids():
		_member(id)
		var placed: Dictionary = Catalog.placed(self, id, Rig.STEP)
		if placed.is_empty() or placed["track"] == null:
			continue
		var track: ItemRig.Track = placed["track"]
		var boxes: Array[ItemRig.Box] = placed["boxes"]
		var member: Rig.Member = placed["member"]
		var interior: Vector3 = placed["interior"]
		var end: Vector3 = track.last()
		var wanted: float = ItemRig.radius_h(member) * Catalog.FREE_TOLERANCE
		(
			assert_float(track.step * (track.pos.size() - 1))
			. override_failure_message("%s: the track is shorter than the 2 s of the ease" % id)
			. is_greater_equal(ItemRig.EASE_LIMIT_S)
		)
		(
			assert_float(ItemRig.free_distance(end, boxes))
			. override_failure_message("%s: not in free water of the items 2 s after the drop" % id)
			. is_greater_equal(wanted)
		)
		var glass: float = minf(interior.x / 2.0 - absf(end.x), interior.z / 2.0 - absf(end.z))
		(
			assert_float(glass)
			. override_failure_message("%s: not in free water of the glass 2 s after the drop" % id)
			. is_greater_equal(wanted)
		)


func test_168_catalog_a_gap_of_1_25_x_the_need_lets_every_species_through() -> void:
	for id: StringName in _ids():
		var member: Rig.Member = _member(id)
		if member == null:
			continue
		var gap: float = ItemRig.need(member) * Catalog.WIDE
		var run: Dictionary = Catalog.channel_run(self, id, gap, Rig.STEP)
		Catalog.expect_pass(self, run, gap, "%s: 1.25 x need (%.2f cm)" % [id, gap * 100.0])


func test_168_catalog_a_gap_of_0_8_x_the_need_turns_every_species_back() -> void:
	for id: StringName in _ids():
		var member: Rig.Member = _member(id)
		if member == null:
			continue
		var gap: float = ItemRig.need(member) * Catalog.NARROW
		var run: Dictionary = Catalog.channel_run(self, id, gap, Rig.STEP, Catalog.TURN_BACK_S)
		Catalog.expect_turn_back(self, run, gap, "%s: 0.8 x need (%.2f cm)" % [id, gap * 100.0])


func test_168_catalog_a_fish_sent_into_a_gap_of_0_8_x_the_need_ends_in_free_water_within_10_s(
) -> void:
	for id: StringName in _ids():
		_member(id)
		Catalog.walk_in(self, id)


## No catalog item of scale 0.2 or more is passable for a bottom dweller: the item reaches into the
## whole band, `band_min - band_margin_m >= top + r_v` is false (asserted from the model with the
## test oracle, and from the production passable mask). Otocinclus joins with #181 with no edit.
func test_168_catalog_no_item_of_scale_0_2_or_more_is_passable_for_a_bottom_dweller() -> void:
	var margin: float = ItemApi.tuning_number(Api.tuning(), "band_margin_m")
	var items: ItemCatalog = ItemRig.catalog()
	for id: StringName in _ids():
		if int(FishApi.field(id, "preferred_zone", 0)) != FishApi.ZONE_BOTTOM:
			continue
		var setup: Rig.Setup = ItemRig.open_one(id, 0.0, 0.0)
		if setup == null:
			assert_bool(false).override_failure_message("%s: no setup" % id).is_true()
			continue
		var member: Rig.Member = setup.members[0]
		var radius: float = float(member.extents.get("horizontal_radius_m"))
		var limit_x: float = setup.interior.x / 2.0 - radius
		var limit_z: float = setup.interior.z / 2.0 - radius
		var made: Array = []
		var uids: Array[String] = []
		var labels: Dictionary[String, String] = {}
		for item_id: StringName in items.get_ids():
			var definition: ItemDefinition = items.get_definition(item_id)
			for scale_value: float in BOTTOM_SCALES:
				for spot: Vector2 in BOTTOM_SPOTS:
					var uid: String = "d%07d" % uids.size()
					var placed: PlacedItem = Factory.item(
						uid, item_id, Vector3(spot.x, 0.0, spot.y), 0.0, scale_value
					)
					var box: ItemRig.Box = ItemRig.item_box(placed, setup.surface)
					var label: String = (
						"%s: %s at scale %.1f, spot (%.2f, %.2f)"
						% [id, item_id, scale_value, spot.x, spot.y]
					)
					var grown: Vector2 = box.half + Vector2(radius, radius)
					var lowest: float = INF
					for corner: Vector2 in [
						Vector2.ZERO,
						Vector2(grown.x, grown.y),
						Vector2(grown.x, -grown.y),
						Vector2(-grown.x, grown.y),
						Vector2(-grown.x, -grown.y)
					]:
						lowest = minf(
							lowest,
							ItemRig.band_low(
								setup,
								member,
								clampf(spot.x + corner.x, -limit_x, limit_x),
								clampf(spot.y + corner.y, -limit_z, limit_z)
							)
						)
					(
						assert_bool(lowest - margin >= box.top + ItemRig.radius_v(member))
						. override_failure_message(label + " is passable by the band rule")
						. is_false()
					)
					var obstacle: Object = ItemApi.from_item(
						placed, definition, float(setup.surface.call(spot.x, spot.y))
					)
					if obstacle == null:
						(
							assert_bool(false)
							. override_failure_message(label + ": no obstacle")
							. is_true()
						)
						continue
					made.append(obstacle)
					uids.append(uid)
					labels[uid] = label
		ItemApi.set_obstacles(setup.sim, ItemApi.set_of(made))
		var blocked: Dictionary = ItemRig.blocked_uids(setup, member)
		for uid: String in uids:
			(
				assert_bool(blocked.has(uid))
				. override_failure_message(labels[uid] + " is passable in the steering mask")
				. is_true()
			)
