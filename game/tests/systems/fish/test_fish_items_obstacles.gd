extends GdUnitTestSuite
## #168 item obstacles (owner: developer; ADR 0016, plan sections 1): every placed item reaches the
## steering model as plain bounds (FishSwimObstacle: the oriented footprint rectangle of
## footprint_cm x and z times scale rotated by rotation_y, from the bed up to the item top) in a
## FishSwimObstacles
## set that is never null (empty by default) and sits in FishSwimWorld.obstacles. The set answers
## containing(point) (the centre point lies in the box, no radius added), crossings(from, to, skip)
## (the boxes a straight segment enters), same_shape(other) (a recolour is not a change) and skips
## unusable items. PlacementRules.is_usable is public so fish and placement share one definition.
## Test decisions: the independent oracle is Box of fish_item_rig.gd (own trigonometry from the BA
## definition), compared with the production contains() on seeded random points; the classes are
## reached late-bound (fish_item_api.gd).

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const Factory := preload("res://tests/helpers/factory.gd")

const POINTS := 600
const POINT_SEED := 4242
const BED_M := 0.03


func _ready_or_fail() -> bool:
	assert_bool(ItemApi.available()).override_failure_message(ItemApi.missing_message()).is_true()
	return ItemApi.available()


func _flat(_x: float, _z: float) -> float:
	return BED_M


func _uneven(x: float, _z: float) -> float:
	return 0.02 + 0.1 * absf(x)


func _stone(uid: String, x: float, z: float, rotation_y: float, item_scale: float) -> PlacedItem:
	return Factory.item(uid, ItemRig.STONE, Vector3(x, 0.0, z), rotation_y, item_scale)


func test_168_an_obstacle_of_an_item_has_the_oriented_footprint_scale_and_top_over_an_uneven_bed(
) -> void:
	if not _ready_or_fail():
		return
	var item: PlacedItem = _stone("a1b2c3d4", 0.1, -0.05, 30.0, 1.5)
	var definition: ItemDefinition = ItemRig.catalog().get_definition(ItemRig.STONE)
	var surface: float = _uneven(0.1, -0.05)
	var obstacle: Object = ItemApi.from_item(item, definition, surface)
	assert_object(obstacle).override_failure_message("from_item gave no obstacle").is_not_null()
	if obstacle == null:
		return
	var size: Vector3 = definition.footprint_cm
	assert_vector(obstacle.get("centre")).is_equal_approx(Vector2(0.1, -0.05), Vector2(1e-9, 1e-9))
	assert_vector(obstacle.get("half_size")).is_equal_approx(
		Vector2(size.x * 1.5 / 200.0, size.z * 1.5 / 200.0), Vector2(1e-9, 1e-9)
	)
	assert_float(float(obstacle.get("angle"))).is_equal_approx(deg_to_rad(30.0), 1e-9)
	(
		assert_float(float(obstacle.get("top_m")))
		. override_failure_message("the top is the bed under the origin plus height x scale")
		. is_equal_approx(surface + size.y * 1.5 / 100.0, 1e-9)
	)


func test_168_contains_agrees_with_the_independent_definition_on_seeded_points() -> void:
	if not _ready_or_fail():
		return
	var box: ItemRig.Box = ItemRig.Box.new(
		"b0000001", Vector2(0.1, -0.05), Vector2(0.0825, 0.03), deg_to_rad(33.0), 0.09
	)
	var obstacle: Object = box.obstacle()
	assert_object(obstacle).is_not_null()
	if obstacle == null:
		return
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = POINT_SEED
	var inside_count: int = 0
	for _index: int in POINTS:
		var point: Vector3 = Vector3(
			random.randf_range(-0.05, 0.25),
			random.randf_range(0.0, 0.2),
			random.randf_range(-0.15, 0.05)
		)
		if (
			absf(box.plan_distance(point.x, point.z)) < 1e-6
			and not box.plan_inside(point.x, point.z)
		):
			continue
		var wanted: bool = box.inside(point)
		inside_count += 1 if wanted else 0
		(
			assert_bool(bool(obstacle.call("contains", point)))
			. override_failure_message("contains(%s) should be %s" % [point, wanted])
			. is_equal(wanted)
		)
	assert_int(inside_count).override_failure_message("the points never hit the box").is_greater(20)


func test_168_contains_adds_no_radius_and_stops_at_the_item_top() -> void:
	if not _ready_or_fail():
		return
	var box: ItemRig.Box = ItemRig.Box.new("b0000002", Vector2.ZERO, Vector2(0.05, 0.03), 0.0, 0.06)
	var obstacle: Object = box.obstacle()
	if obstacle == null:
		assert_bool(false).override_failure_message("obstacle missing").is_true()
		return
	assert_bool(bool(obstacle.call("contains", Vector3(0.0, 0.03, 0.0)))).is_true()
	assert_bool(bool(obstacle.call("contains", Vector3(0.049, 0.059, 0.029)))).is_true()
	assert_bool(bool(obstacle.call("contains", Vector3(0.051, 0.03, 0.0)))).is_false()
	assert_bool(bool(obstacle.call("contains", Vector3(0.0, 0.03, 0.031)))).is_false()
	assert_bool(bool(obstacle.call("contains", Vector3(0.0, 0.061, 0.0)))).is_false()


func test_168_a_rotated_obstacle_follows_the_rotation_of_the_placement_rules() -> void:
	if not _ready_or_fail():
		return
	# A 20 x 4 cm footprint turned 90 degrees reaches 10 cm along z and 2 cm along x.
	var box: ItemRig.Box = ItemRig.Box.new(
		"b0000003", Vector2(0.0, 0.0), Vector2(0.10, 0.02), deg_to_rad(90.0), 0.05
	)
	var obstacle: Object = box.obstacle()
	if obstacle == null:
		assert_bool(false).override_failure_message("obstacle missing").is_true()
		return
	assert_bool(bool(obstacle.call("contains", Vector3(0.0, 0.01, 0.09)))).is_true()
	assert_bool(bool(obstacle.call("contains", Vector3(0.0, 0.01, -0.09)))).is_true()
	assert_bool(bool(obstacle.call("contains", Vector3(0.09, 0.01, 0.0)))).is_false()
	assert_bool(bool(obstacle.call("contains", Vector3(0.019, 0.01, 0.0)))).is_true()


func test_168_crossings_count_the_boxes_a_straight_segment_enters() -> void:
	if not _ready_or_fail():
		return
	var first: ItemRig.Box = ItemRig.Box.new(
		"b0000004", Vector2(0.0, 0.0), Vector2(0.03, 0.03), 0.0, 0.1
	)
	var second: ItemRig.Box = ItemRig.Box.new(
		"b0000005", Vector2(0.2, 0.0), Vector2(0.03, 0.03), 0.0, 0.1
	)
	var obstacles_set: Object = ItemApi.set_of([first.obstacle(), second.obstacle()])
	if obstacles_set == null:
		assert_bool(false).override_failure_message("obstacles_set missing").is_true()
		return
	var none: PackedInt32Array = PackedInt32Array()
	var low: float = 0.05
	(
		assert_int(
			int(
				obstacles_set.call(
					"crossings", Vector3(-0.1, low, 0.0), Vector3(0.1, low, 0.0), none
				)
			)
		)
		. is_equal(1)
	)
	(
		assert_int(
			int(
				obstacles_set.call(
					"crossings", Vector3(-0.1, low, 0.0), Vector3(0.3, low, 0.0), none
				)
			)
		)
		. is_equal(2)
	)
	(
		assert_int(
			int(
				obstacles_set.call(
					"crossings", Vector3(-0.1, low, 0.1), Vector3(0.3, low, 0.1), none
				)
			)
		)
		. is_equal(0)
	)
	(
		assert_int(
			int(
				obstacles_set.call(
					"crossings", Vector3(-0.1, 0.15, 0.0), Vector3(0.3, 0.15, 0.0), none
				)
			)
		)
		. override_failure_message("a segment above the tops enters no box")
		. is_equal(0)
	)
	var skip_first: PackedInt32Array = PackedInt32Array([0])
	(
		assert_int(
			int(
				obstacles_set.call(
					"crossings", Vector3(0.0, low, 0.0), Vector3(0.3, low, 0.0), skip_first
				)
			)
		)
		. override_failure_message("skip leaves the overlapped item out")
		. is_equal(1)
	)


func test_168_containing_gives_the_indices_of_the_boxes_around_a_point() -> void:
	if not _ready_or_fail():
		return
	var first: ItemRig.Box = ItemRig.Box.new(
		"b0000006", Vector2(0.0, 0.0), Vector2(0.05, 0.05), 0.0, 0.1
	)
	var second: ItemRig.Box = ItemRig.Box.new(
		"b0000007", Vector2(0.1, 0.0), Vector2(0.05, 0.05), 0.0, 0.1
	)
	var obstacles_set: Object = ItemApi.set_of([first.obstacle(), second.obstacle()])
	if obstacles_set == null:
		assert_bool(false).override_failure_message("obstacles_set missing").is_true()
		return
	assert_int(int(obstacles_set.call("size"))).is_equal(2)
	(
		assert_array(
			Array(obstacles_set.call("containing", Vector3(0.02, 0.05, 0.0)) as PackedInt32Array)
		)
		. is_equal([0])
	)
	(
		assert_array(
			Array(obstacles_set.call("containing", Vector3(0.12, 0.05, 0.0)) as PackedInt32Array)
		)
		. is_equal([1])
	)
	(
		assert_array(
			Array(obstacles_set.call("containing", Vector3(0.0, 0.5, 0.0)) as PackedInt32Array)
		)
		. is_empty()
	)
	(
		assert_array(
			Array(obstacles_set.call("containing", Vector3(0.3, 0.05, 0.0)) as PackedInt32Array)
		)
		. is_empty()
	)


func test_168_same_shape_ignores_a_recolour_and_sees_a_move_a_turn_or_a_resize() -> void:
	if not _ready_or_fail():
		return
	var definition: ItemDefinition = ItemRig.catalog().get_definition(ItemRig.STONE)
	var base: PlacedItem = _stone("a0000001", 0.1, 0.05, 20.0, 1.0)
	var tinted: PlacedItem = base.copy()
	tinted.has_colour = true
	tinted.colour = Color(0.2, 0.4, 0.6)
	var moved: PlacedItem = base.copy()
	moved.position = Vector3(0.12, 0.0, 0.05)
	var turned: PlacedItem = base.copy()
	turned.rotation_y = 50.0
	var bigger: PlacedItem = base.copy()
	bigger.scale = 1.25
	var sets: Array[Object] = []
	for item: PlacedItem in [base, tinted, moved, turned, bigger]:
		var one: Object = ItemApi.from_item(item, definition, BED_M)
		sets.append(ItemApi.set_of([one]))
	if sets[0] == null:
		assert_bool(false).override_failure_message("obstacles_set missing").is_true()
		return
	(
		assert_bool(bool(sets[0].call("same_shape", sets[1])))
		. override_failure_message("recolour")
		. is_true()
	)
	assert_bool(bool(sets[0].call("same_shape", sets[0]))).is_true()
	(
		assert_bool(bool(sets[0].call("same_shape", sets[2])))
		. override_failure_message("move")
		. is_false()
	)
	(
		assert_bool(bool(sets[0].call("same_shape", sets[3])))
		. override_failure_message("turn")
		. is_false()
	)
	(
		assert_bool(bool(sets[0].call("same_shape", sets[4])))
		. override_failure_message("scale")
		. is_false()
	)
	var empty: Object = ItemApi.empty_set()
	assert_bool(bool(empty.call("same_shape", ItemApi.empty_set()))).is_true()
	assert_bool(bool(empty.call("same_shape", sets[0]))).is_false()


func test_168_from_items_skips_unusable_items_and_reads_the_bed_at_the_origin() -> void:
	if not _ready_or_fail():
		return
	var good: PlacedItem = _stone("a0000002", 0.2, 0.0, 0.0, 1.0)
	var flat: PlacedItem = _stone("a0000003", -0.2, 0.0, 0.0, 0.0)
	var unknown: PlacedItem = Factory.item("a0000004", &"no_such_item", Vector3.ZERO, 0.0, 1.0)
	var negative: PlacedItem = _stone("a0000005", 0.0, 0.1, 0.0, -1.0)
	var items: Array[PlacedItem] = [good, flat, unknown, negative]
	var obstacles_set: Object = ItemApi.from_items(items, ItemRig.catalog(), _uneven)
	if obstacles_set == null:
		assert_bool(false).override_failure_message("from_items gave no set").is_true()
		return
	(
		assert_int(int(obstacles_set.call("size")))
		. override_failure_message("only the usable item remains")
		. is_equal(1)
	)
	var top: float = _uneven(0.2, 0.0) + ItemRig.footprint_cm(ItemRig.STONE).y / 100.0
	assert_float(float((obstacles_set.call("get_at", 0) as Object).get("top_m"))).is_equal_approx(
		top, 1e-9
	)
	assert_bool(bool(obstacles_set.call("is_empty"))).is_false()


func test_168_the_empty_set_is_the_default_of_the_world_and_of_from_items() -> void:
	if not _ready_or_fail():
		return
	var world: Object = Rig.world_of(Rig.LARGE)
	if world == null:
		assert_bool(false).override_failure_message("the world class is missing").is_true()
		return
	var obstacles: Object = world.get("obstacles") as Object
	(
		assert_object(obstacles)
		. override_failure_message("FishSwimWorld.obstacles is null")
		. is_not_null()
	)
	if obstacles == null:
		return
	assert_bool(bool(obstacles.call("is_empty"))).is_true()
	assert_int(int(obstacles.call("size"))).is_equal(0)
	assert_bool(bool(obstacles.call("containing", Vector3.ZERO).is_empty())).is_true()
	var none: Array[PlacedItem] = []
	var made: Object = ItemApi.from_items(none, ItemRig.catalog(), _flat)
	assert_bool(made != null and bool(made.call("is_empty"))).is_true()


func test_168_placement_rules_and_the_fish_share_one_usable_definition() -> void:
	var definition: ItemDefinition = ItemRig.catalog().get_definition(ItemRig.STONE)
	var good: Variant = ItemApi.is_usable(definition, _stone("a0000006", 0.0, 0.0, 0.0, 1.0))
	(
		assert_bool(good != null)
		. override_failure_message("PlacementRules.is_usable is not public")
		. is_true()
	)
	if good == null:
		return
	assert_bool(bool(good)).is_true()
	assert_bool(bool(ItemApi.is_usable(null, _stone("a0000007", 0.0, 0.0, 0.0, 1.0)))).is_false()
	(
		assert_bool(bool(ItemApi.is_usable(definition, _stone("a0000008", 0.0, 0.0, 0.0, 0.0))))
		. is_false()
	)
