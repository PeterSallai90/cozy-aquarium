extends GdUnitTestSuite
## #168 precondition of the 10-item runs (BA decisions on the criterion "Fixture preconditions of
## the 10-item run"; ADR 0016 Amendment 4, owner: tester): for each species the seeded layout (seed
## 4242, the one of fish_item_runs.gd, the same for all three species) leaves a main connected free
## area that holds at least 50 percent of the free space of the species, and every fish start lies
## in that area, at least the avoidance radius from every item and from the glass. The check is a
## flood fill from the model (fish_item_fixture.gd), not FishSwimRoute.plan: the fill has no node
## or length limits, so it cannot mistake a planner limit for a sealed tank. A failure here is a
## FIXTURE ERROR (a start inside an item or in a sealed pocket, a layout that splits the tank),
## never behaviour under test, and no fish is exempted from the checks of the run.
## A second test asks FishSwimRoute.plan for a route from every start to the middle of the main
## area; a failure there is a PLANNER LIMIT, not a fixture problem.

const FishApi := preload("res://tests/helpers/fish_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const Api := preload("res://tests/helpers/fish_swim_api.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const Runs := preload("res://tests/helpers/fish_item_runs.gd")
const Fixture := preload("res://tests/helpers/fish_item_fixture.gd")
const RouteRig := preload("res://tests/helpers/fish_route_rig.gd")


func _prepared(id: StringName) -> Runs.Prep:
	var prep: Runs.Prep = Runs.prepare(id, true)
	assert_bool(ItemApi.available()).override_failure_message(ItemApi.missing_message()).is_true()
	(
		assert_str(prep.message)
		. override_failure_message("FIXTURE ERROR, not a steering failure: " + prep.message)
		. is_empty()
	)
	return prep


func _species_case(id: StringName) -> void:
	var prep: Runs.Prep = _prepared(id)
	if not prep.ok():
		return
	# Everything below is read again from the model and the simulation, not from the helper's own
	# bookkeeping.
	var layout: Runs.Layout = prep.layout
	var member: Rig.Member = prep.setup.members[0]
	var fixture: Fixture = Fixture.new(prep.setup, member, layout.catalog)
	var plan: Fixture.Plan = fixture.plan(layout.model.get_items())
	assert_int(layout.model.get_item_count()).is_equal(Runs.ITEMS)
	(
		assert_float(plan.main_share())
		. override_failure_message("FIXTURE ERROR: " + fixture.share_problem(plan))
		. is_greater_equal(Fixture.MIN_MAIN_SHARE)
	)
	var obs: Rig.Observer = Rig.Observer.new(prep.setup)
	obs.read()
	assert_int(obs.count).is_equal(Runs.GROUP_SIZE[id])
	for index: int in obs.count:
		var why: String = fixture.start_problem(plan, obs.position[index])
		var message: String = (
			"FIXTURE ERROR, not a steering failure: %s fish %d starts at (%.3f, %.3f): %s"
			% [id, index, obs.position[index].x, obs.position[index].z, why]
		)
		assert_str(why).override_failure_message(message).is_empty()


func _route_case(id: StringName) -> void:
	if not RouteRig.available():
		assert_bool(false).override_failure_message(RouteRig.missing_message()).is_true()
		return
	var prep: Runs.Prep = _prepared(id)
	if not prep.ok():
		return
	var fixture: Fixture = prep.fixture
	var world: FishSwimWorld = prep.setup.world as FishSwimWorld
	var tuning: FishSwimTuning = Api.tuning() as FishSwimTuning
	var items: FishSwimItems = FishSwimItems.new(tuning)
	var script: GDScript = ItemApi.script_of(RouteRig.ROUTE_PATH)
	var middle: Vector2 = Vector2.ZERO
	var best: float = INF
	for cell: int in fixture.columns * fixture.rows:
		if prep.plan.label[cell] == prep.plan.main:
			var at: Vector2 = fixture.centre_of(cell)
			if at.length() < best:
				best = at.length()
				middle = at
	for index: int in prep.setup.members.size():
		var member: Rig.Member = prep.setup.members[index]
		var params: FishSwimParams = member.params as FishSwimParams
		var mask: PackedByteArray = items.passable_mask(world, params)
		var start: Vector3 = prep.starts[index]
		var out: PackedVector2Array = PackedVector2Array()
		var found: bool = bool(
			script.call("plan", world, params, tuning, mask, Vector2(start.x, start.z), middle, out)
		)
		var message: String = (
			(
				"PLANNER LIMIT, not a fixture problem: %s fish %d at (%.3f, %.3f) has no route "
				+ "to the middle (%.3f, %.3f) of its main area"
			)
			% [id, index, start.x, start.z, middle.x, middle.y]
		)
		assert_bool(found).override_failure_message(message).is_true()


func test_168_the_10_item_layout_keeps_every_fish_start_in_the_main_area_for_neon_tetras() -> void:
	_species_case(FishApi.NEON)


func test_168_the_10_item_layout_keeps_every_fish_start_in_the_main_area_for_corydoras() -> void:
	_species_case(FishApi.CORY)


func test_168_the_10_item_layout_keeps_every_fish_start_in_the_main_area_for_angelfish() -> void:
	_species_case(FishApi.ANGEL)


func test_168_the_planner_routes_every_neon_tetra_start_to_the_middle_of_the_main_area() -> void:
	_route_case(FishApi.NEON)


func test_168_the_planner_routes_every_corydoras_start_to_the_middle_of_the_main_area() -> void:
	_route_case(FishApi.CORY)


func test_168_the_planner_routes_every_angelfish_start_to_the_middle_of_the_main_area() -> void:
	_route_case(FishApi.ANGEL)
