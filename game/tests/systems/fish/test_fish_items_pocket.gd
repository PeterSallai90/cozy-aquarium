extends GdUnitTestSuite
## #168 the pocket probe (ADR 0016 Amendment 4, owner: developer; tester list 2): an angelfish in a
## hand-built pocket of items and glass with one exit of 1.5 x its need leaves it within 20 s, is
## never over or inside an item and never in a gap under its need; the targets the stuck rule picks
## in the pocket lie at least one body length from the fish.
##
## The pocket (large tank, water-line boxes, so nothing can be swum over): a 30 x 24 cm room
## from the glass at x = -0.5 to its end wall at x = -0.2, walls 1 cm thick. The end wall has the
## exit in the middle. The upper wall has a decoy gap of 0.8 x the need (a closed gap) that a
## fish must never enter. The fish starts inside, facing away from the exit.

const FishApi := preload("res://tests/helpers/fish_api.gd")
const Api := preload("res://tests/helpers/fish_swim_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")

const LEAVE_S := 20.0
const STUCK_CALLS := 12
const EXIT_FACTOR := 1.5
const DECOY_FACTOR := 0.8
const SEALED_FACTOR := 0.8
const SEEDS: Array[int] = [777, 778, 779]
const START := Vector2(-0.35, 0.05)
const WALL := 0.01
const HALF_Z := 0.12
const END_X := -0.2
const DECOY_X := -0.36
## Where the stuck rule fires in the pocket (plan x, z): near the end wall, the glass and a corner.
const SPOTS: Array[Vector2] = [
	Vector2(-0.26, 0.0),
	Vector2(-0.26, 0.08),
	Vector2(-0.3, -0.08),
	Vector2(-0.45, 0.05),
	Vector2(-0.46, -0.08),
	Vector2(-0.35, 0.0),
]


class Pocket:
	extends RefCounted
	var boxes: Array[ItemRig.Box] = []
	## The decoy gap: x from, x to, and the z span of the wall it cuts.
	var decoy_x: Vector2 = Vector2.ZERO
	var decoy_z: Vector2 = Vector2.ZERO

	## True when the plan point lies outside the pocket rectangle.
	func outside(point: Vector3) -> bool:
		return point.x > END_X or absf(point.z) > HALF_Z + WALL

	func in_decoy(point: Vector3) -> bool:
		return (
			point.x > decoy_x.x
			and point.x < decoy_x.y
			and point.z > decoy_z.x
			and point.z < decoy_z.y
		)


## The pocket for a fish whose need is `need`: an exit of `exit_factor` x need in the end wall.
func _pocket(setup: Rig.Setup, need: float, exit_factor: float) -> Pocket:
	var made: Pocket = Pocket.new()
	var top: float = setup.water_line
	var exit_half: float = need * exit_factor / 2.0
	var decoy_end: float = DECOY_X + need * DECOY_FACTOR
	made.decoy_x = Vector2(DECOY_X, decoy_end)
	made.decoy_z = Vector2(HALF_Z, HALF_Z + WALL)
	made.boxes = [
		ItemRig.slab("e1000001", Vector2(-0.5, -HALF_Z - WALL), Vector2(END_X, -HALF_Z), top),
		ItemRig.slab("e1000002", Vector2(-0.5, HALF_Z), Vector2(DECOY_X, HALF_Z + WALL), top),
		ItemRig.slab("e1000003", Vector2(decoy_end, HALF_Z), Vector2(END_X, HALF_Z + WALL), top),
		ItemRig.slab(
			"e1000004", Vector2(END_X - WALL, -HALF_Z - WALL), Vector2(END_X, -exit_half), top
		),
		ItemRig.slab(
			"e1000005", Vector2(END_X - WALL, exit_half), Vector2(END_X, HALF_Z + WALL), top
		),
	]
	return made


func _setup(seed_value: int) -> Rig.Setup:
	var setup: Rig.Setup = ItemRig.open_one(
		FishApi.ANGEL, START.x, START.y, 0.5, Rig.LARGE, -PI / 2.0, seed_value
	)
	if setup == null or not ItemApi.available():
		assert_bool(false).override_failure_message(ItemApi.missing_message()).is_true()
		return null
	return setup


func _fixture(setup: Rig.Setup, exit_factor: float) -> Pocket:
	var member: Rig.Member = setup.members[0]
	var made: Pocket = _pocket(setup, ItemRig.need(member), exit_factor)
	ItemRig.apply(setup, made.boxes)
	# The fixture: every wall reaches above the band of the angelfish (it cannot swim over any),
	# and the room beside the decoy has no way round, so the decoy is a closed gap.
	for box: ItemRig.Box in made.boxes:
		assert_str(ItemRig.tall_problem(setup, member, box, box.centre.x, box.centre.y)).is_empty()
	return made


func test_168_an_angelfish_leaves_a_pocket_with_one_exit_of_1_5_x_its_need_within_20_s() -> void:
	for seed_value: int in SEEDS:
		var setup: Rig.Setup = _setup(seed_value)
		if setup == null:
			return
		var made: Pocket = _fixture(setup, EXIT_FACTOR)
		var track: ItemRig.Track = ItemRig.record(setup, LEAVE_S)
		var label: String = "seed %d" % seed_value
		var left: int = -1
		for index: int in track.pos.size():
			if made.outside(track.pos[index]):
				left = index
				break
		(
			assert_int(left)
			. override_failure_message(
				"%s: still in the pocket after %.0f s, last at %s" % [label, LEAVE_S, track.last()]
			)
			. is_greater_equal(0)
		)
		(
			assert_float(ItemRig.inside_run(track, made.boxes))
			. override_failure_message("%s: the centre was inside an item" % label)
			. is_equal(0.0)
		)
		var blocked: Dictionary = ItemRig.blocked_uids(setup, setup.members[0])
		var overs: ItemRig.Overs = ItemRig.over_entries(track, made.boxes, blocked)
		(
			assert_int(overs.entries)
			. override_failure_message("%s: over an item: %s" % [label, overs.report()])
			. is_equal(0)
		)
		var in_decoy: int = 0
		for point: Vector3 in track.pos:
			if made.in_decoy(point):
				in_decoy += 1
		(
			assert_int(in_decoy)
			. override_failure_message(
				"%s: %d samples in the gap under its need" % [label, in_decoy]
			)
			. is_equal(0)
		)


## The targets the stuck rule picks (FishSwimSim._unstick, called as the sim calls it after
## stuck_time_s of low speed, which is not reliably reached by a fish that dithers in front of a
## wall): the fish is put at each of SPOTS in turn in cruise mode, the rule runs, and the distance
## (plan) from the fish to the target it picked is returned.
func _stuck_distances(setup: Rig.Setup) -> PackedFloat64Array:
	var member: Rig.Member = setup.members[0]
	var by_uid: Dictionary = setup.sim.get("_by_uid") as Dictionary
	var inner: FishSwimMember = by_uid[member.uid] as FishSwimMember
	var distances: PackedFloat64Array = PackedFloat64Array()
	for turn: int in STUCK_CALLS:
		var spot: Vector2 = SPOTS[turn % SPOTS.size()]
		inner.position = Vector3(
			spot.x, ItemRig.height_in_band(setup, member, spot.x, spot.y), spot.y
		)
		inner.mode = Api.mode_id("CRUISE") as FishSwimState.Mode
		setup.sim.call("step", Rig.STEP)
		inner.position = Vector3(
			spot.x, ItemRig.height_in_band(setup, member, spot.x, spot.y), spot.y
		)
		setup.sim.call("_unstick", inner)
		distances.append(
			Vector2(inner.position.x, inner.position.z).distance_to(
				Vector2(inner.target.x, inner.target.z)
			)
		)
	return distances


func _expect_far(setup: Rig.Setup, label: String) -> void:
	(
		assert_bool(setup.sim.has_method("_unstick"))
		. override_failure_message("FishSwimSim._unstick is missing")
		. is_true()
	)
	var length: float = float(setup.members[0].params.get("body_length_m"))
	var distances: PackedFloat64Array = _stuck_distances(setup)
	for index: int in distances.size():
		(
			assert_float(distances[index])
			. override_failure_message(
				(
					"%s: the stuck rule picked a target %.4f m from the fish at %s, under one body length %.4f m"
					% [label, distances[index], SPOTS[index % SPOTS.size()], length]
				)
			)
			. is_greater_equal(length - 1.0e-6)
		)


func test_168_the_stuck_rule_targets_in_a_pocket_with_an_exit_lie_a_body_length_away() -> void:
	var setup: Rig.Setup = _setup(Rig.SIM_SEED)
	if setup == null:
		return
	_fixture(setup, EXIT_FACTOR)
	_expect_far(setup, "pocket with an exit")


## The exit is narrower than the need: the pocket is sealed and no target outside has a route, so
## the rule must still pick a target a body length away, not a few millimetres off.
func test_168_the_stuck_rule_targets_in_a_sealed_pocket_lie_a_body_length_away() -> void:
	var setup: Rig.Setup = _setup(Rig.SIM_SEED)
	if setup == null:
		return
	_fixture(setup, SEALED_FACTOR)
	_expect_far(setup, "sealed pocket")
