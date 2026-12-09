extends GdUnitTestSuite
## #168 regressions of the angelfish freeze (developer defect D1) and the corydoras sink (D2),
## written from the code-reviewer ruling: an item that lands on, or right beside, a fish that is
## hovering (idle) must not freeze it. The fish leaves the footprint grown by its avoidance radius
## times item_gate_ratio within 10 s, never goes back inside the stop line (the avoidance radius),
## and is never slow for more than 6 s. D2: a corydoras a stone has landed under, 0.0232 m above the
## top, never sinks below top + vertical radius while it is over the bare footprint (the descent
## stops there, ADR 0016 Amendment 3 update). The fish is idle at the
## moment the item appears: the sim seed is the first of a short seeded series that starts the fish
## idle, so the case stays deterministic.

const FishApi := preload("res://tests/helpers/fish_api.gd")
const Api := preload("res://tests/helpers/fish_swim_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const Factory := preload("res://tests/helpers/factory.gd")

const LEAVE_S := 10.0
const RUN_S := 20.0
const BESIDE_M := 0.003
const SEEDS := 60
const SINK_HEIGHT_M := 0.0232
const FISH_X := 0.1
const FISH_Z := 0.0


## One-fish setups with the fish at `at`, one for every sim seed of the series (SEEDS from
## Rig.SIM_SEED) whose fish starts idle: the idle time left differs per seed, and a freeze shows
## in the long ones. Empty when no seed starts the fish idle.
func _hovering(id: StringName, at: Vector3, seeds: int = SEEDS) -> Array[Rig.Setup]:
	var found: Array[Rig.Setup] = []
	var uid: String = Rig.uids(1)[0]
	for offset: int in seeds:
		var pose: Object = Api.pose_of(at, PI / 2.0)
		var setup: Rig.Setup = Rig.open(
			Rig.LARGE, [Rig.entry(id, uid, null, pose)], Callable(), null, Rig.SIM_SEED + offset
		)
		if setup == null or not ItemApi.available():
			return found
		var obs: Rig.Observer = Rig.Observer.new(setup)
		obs.read()
		if obs.mode[0] == Api.mode_id("IDLE"):
			found.append(setup)
	return found


func _drop(setup: Rig.Setup, id: StringName, centre: Vector3) -> ItemRig.Box:
	var item: PlacedItem = Factory.item("d5000001", id, centre, 0.0, 1.0)
	var box: ItemRig.Box = ItemRig.item_box(item, setup.surface)
	ItemApi.set_obstacles(setup.sim, ItemApi.set_of([box.obstacle()]))
	return box


func _expect_leaves(setup: Rig.Setup, box: ItemRig.Box, label: String) -> void:
	var member: Rig.Member = setup.members[0]
	var radius: float = ItemRig.radius_h(member)
	var grown: float = radius * ItemApi.tuning_number(Api.tuning(), "item_gate_ratio")
	var track: ItemRig.Track = ItemRig.record(setup, RUN_S)
	var left: int = -1
	for index: int in track.pos.size():
		if box.plan_distance(track.pos[index].x, track.pos[index].z) >= grown:
			left = index
			break
	(
		assert_bool(left >= 0 and left * track.step <= LEAVE_S)
		. override_failure_message(
			(
				"%s: the fish did not leave the grown footprint within %.0f s (left at index %d)"
				% [label, LEAVE_S, left]
			)
		)
		. is_true()
	)
	if left >= 0:
		for index: int in range(left, track.pos.size()):
			var gap: float = box.plan_distance(track.pos[index].x, track.pos[index].z)
			if gap < radius - 0.0005:
				(
					assert_bool(false)
					. override_failure_message(
						(
							"%s: the fish went back to %.4f m from the stone (stop line %.4f m) at t=%.2f s"
							% [label, gap, radius, index * track.step]
						)
					)
					. is_true()
				)
				break
	(
		assert_float(ItemRig.slow_streak(track))
		. override_failure_message(label + ": slow for more than 6 s")
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)
	var held: float = 0.0
	var run: float = 0.0
	for index: int in track.pos.size():
		var inside: bool = box.plan_distance(track.pos[index].x, track.pos[index].z) < grown
		if inside and track.speed[index] < 1.0e-6:
			run += track.step
			held = maxf(held, run)
		else:
			run = 0.0
	(
		assert_float(held)
		. override_failure_message(
			"%s: held at speed 0 inside the grown footprint for %.2f s" % [label, held]
		)
		. is_less_equal(ItemRig.SLOW_LIMIT_S)
	)


## An amphora (14 cm high) drops with its centre `offset` from a hovering angelfish that is
## `above_top` metres above its top (the owner's long run: the fish hovered 0.007 m over a freshly
## added amphora).
func _angel_case(offset: Vector2, label: String, above_top: float) -> void:
	if not ItemApi.available():
		assert_bool(false).override_failure_message(ItemApi.missing_message()).is_true()
		return
	var probe: Rig.Setup = ItemRig.open_one(FishApi.ANGEL, FISH_X, FISH_Z)
	if probe == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return
	var item: PlacedItem = Factory.item("d5000001", ItemRig.AMPHORA, Vector3.ZERO, 0.0, 1.0)
	var top: float = ItemRig.item_box(item, probe.surface).top
	var setups: Array[Rig.Setup] = _hovering(
		FishApi.ANGEL, Vector3(FISH_X, top + above_top, FISH_Z)
	)
	(
		assert_bool(setups.is_empty())
		. override_failure_message("fixture: no seed starts the fish idle")
		. is_false()
	)
	for index: int in setups.size():
		var box: ItemRig.Box = _drop(
			setups[index], ItemRig.AMPHORA, Vector3(FISH_X + offset.x, 0.0, FISH_Z + offset.y)
		)
		_expect_leaves(setups[index], box, "%s (idle seed %d)" % [label, index])


func _half() -> Vector2:
	var size: Vector3 = ItemRig.footprint_cm(ItemRig.AMPHORA)
	return Vector2(size.x / 200.0, size.z / 200.0)


## The amphora's +x face is 3 mm from the fish centre (the fish is outside the footprint).
func test_168_an_amphora_placed_3_mm_beside_a_hovering_angelfish_does_not_freeze_it() -> void:
	_angel_case(
		Vector2(-(_half().x + BESIDE_M), 0.0), "amphora 3 mm beside a hovering angelfish", 0.007
	)


## The amphora lands under the fish, 1 cm inside its +z face, and the fish has to leave along the
## edge.
func test_168_an_amphora_landed_under_a_hovering_angelfish_lets_it_exit_along_the_edge() -> void:
	_angel_case(
		Vector2(0.0, -(_half().y - 0.01)), "amphora landed under a hovering angelfish", 0.007
	)


## No fish stays at speed 0 inside a grown footprint (ADR 0016 Amendment 3 update): an item landed
## under a fish, a fish that starts in the grown ring of an item it cannot pass over, and a fish
## skimming just below top + r_v over a landed item. Each leaves within 10 s, with no speed-0 stay
## and no slow stretch over 6 s.
func test_168_no_fish_stays_at_speed_0_inside_the_grown_footprint_of_an_item() -> void:
	var reach: float = ItemRig.radius_v(Rig.member_of(FishApi.ANGEL, Rig.uids(1)[0]))
	_angel_case(Vector2.ZERO, "landed under, speed 0", 0.007)
	_angel_case(Vector2(-(_half().x + 0.012), 0.0), "in the grown ring, speed 0", 0.007)
	_angel_case(Vector2.ZERO, "skimming just below top + r_v, speed 0", reach - 0.003)


## D2: the corydoras is 0.0232 m above the top when the stone lands; while it is over the stone it
## must not sink below top + vertical radius.
func test_168_a_corydoras_over_a_landed_stone_never_sinks_below_the_top_plus_its_radius() -> void:
	if not ItemApi.available():
		assert_bool(false).override_failure_message(ItemApi.missing_message()).is_true()
		return
	var probe: Rig.Setup = ItemRig.open_one(FishApi.CORY, FISH_X, FISH_Z)
	if probe == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return
	var item: PlacedItem = Factory.item("d5000001", ItemRig.STONE, Vector3.ZERO, 0.0, 1.0)
	var top: float = ItemRig.item_box(item, probe.surface).top
	var found: Array[Rig.Setup] = _hovering(
		FishApi.CORY, Vector3(FISH_X, top + SINK_HEIGHT_M, FISH_Z), 10
	)
	(
		assert_bool(found.is_empty())
		. override_failure_message("fixture: no seed starts the fish idle")
		. is_false()
	)
	if found.is_empty():
		return
	var setup: Rig.Setup = found[0]
	var box: ItemRig.Box = _drop(setup, ItemRig.STONE, Vector3(FISH_X, 0.0, FISH_Z))
	var wanted: float = top + ItemRig.radius_v(setup.members[0])
	var track: ItemRig.Track = ItemRig.record(setup, RUN_S)
	for index: int in track.pos.size():
		var at: Vector3 = track.pos[index]
		if box.plan_inside(at.x, at.z) and at.y < wanted:
			(
				assert_bool(false)
				. override_failure_message(
					(
						"t=%.2f s: the corydoras sank to %.4f m over the stone, under top + radius %.4f m"
						% [index * track.step, at.y, wanted]
					)
				)
				. is_true()
			)
			break
