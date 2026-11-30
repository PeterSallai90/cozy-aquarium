extends GdUnitTestSuite
## #168 precondition of the 10-item runs (ADR 0016 Amendment 4, owner: tester; tester list 3): for
## each species the seeded layout (seed 4242, the one of fish_item_runs.gd) leaves the free space
## connected, that is FishSwimRoute.plan succeeds from every fish's start to the middle of the tank
## (or to the nearest free point when the middle is covered). A failure here is a FIXTURE problem
## (the layout traps the species or the route limits are too tight for it), reported as such, not a
## steering failure.
##
## A start that lies inside the grown footprint of an item (the fish is placed before the items are)
## is first moved to the nearest free point, as the escape of the steering does.

const FishApi := preload("res://tests/helpers/fish_api.gd")
const Api := preload("res://tests/helpers/fish_swim_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const Runs := preload("res://tests/helpers/fish_item_runs.gd")
const RouteRig := preload("res://tests/helpers/fish_route_rig.gd")


func _free_point(
	setup: Rig.Setup, member: Rig.Member, at: Vector3, tuning: FishSwimTuning
) -> Vector3:
	var world: FishSwimWorld = setup.world as FishSwimWorld
	return FishSwimLimits.nearest_valid(
		world,
		member.params as FishSwimParams,
		at,
		tuning.wall_margin_m,
		tuning.band_inset_m,
		FishSwimLimits.Vertical.new(),
		tuning,
		true
	)


func _species_case(id: StringName) -> void:
	if not RouteRig.available():
		assert_bool(false).override_failure_message(RouteRig.missing_message()).is_true()
		return
	var setup: Rig.Setup = Rig.open(Rig.LARGE, Rig.crowd(id, Runs.GROUP_SIZE[id]))
	if setup == null or not ItemApi.available():
		assert_bool(false).override_failure_message(ItemApi.missing_message()).is_true()
		return
	var layout: Runs.Layout = Runs.Layout.new(setup, Runs.LAYOUT_SEED)
	layout.fill(Runs.ITEMS)
	layout.push()
	var tuning: FishSwimTuning = Api.tuning() as FishSwimTuning
	var world: FishSwimWorld = setup.world as FishSwimWorld
	var items: FishSwimItems = FishSwimItems.new(tuning)
	var obs: Rig.Observer = Rig.Observer.new(setup)
	obs.read()
	var script: GDScript = ItemApi.script_of(RouteRig.ROUTE_PATH)
	for index: int in setup.members.size():
		var member: Rig.Member = setup.members[index]
		var params: FishSwimParams = member.params as FishSwimParams
		var mask: PackedByteArray = items.passable_mask(world, params)
		var middle: Vector3 = Vector3(0.0, ItemRig.height_in_band(setup, member, 0.0, 0.0), 0.0)
		var goal: Vector3 = _free_point(setup, member, middle, tuning)
		var start: Vector3 = _free_point(setup, member, obs.position[index], tuning)
		var out: PackedVector2Array = PackedVector2Array()
		var found: bool = bool(
			script.call(
				"plan",
				world,
				params,
				tuning,
				mask,
				Vector2(start.x, start.z),
				Vector2(goal.x, goal.z),
				out
			)
		)
		var message: String = "FIXTURE PROBLEM, not a steering failure: "
		message += (
			"%s fish %d at (%.3f, %.3f) has no route to (%.3f, %.3f) "
			% [id, index, start.x, start.z, goal.x, goal.z]
		)
		message += "in the %d-item layout of seed %d" % [world.obstacles.size(), Runs.LAYOUT_SEED]
		assert_bool(found).override_failure_message(message).is_true()


func test_168_the_10_item_layout_leaves_the_tank_connected_for_neon_tetras() -> void:
	_species_case(FishApi.NEON)


func test_168_the_10_item_layout_leaves_the_tank_connected_for_corydoras() -> void:
	_species_case(FishApi.CORY)


func test_168_the_10_item_layout_leaves_the_tank_connected_for_angelfish() -> void:
	_species_case(FishApi.ANGEL)
