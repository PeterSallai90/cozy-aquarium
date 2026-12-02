extends GdUnitTestSuite
## #168 FishView item wiring (owner: developer; BA decisions on the signals, Q6 and Q9, ADR 0016 and
## plan section 2): FishView listens to item_added, item_changed and item_removed next to the tank,
## substrate and heightmap signals, so add, move, rotate, delete, undo and redo reach the steering
## model from the next step, and a model_reset rebuilds the layout from the model; an item committed
## on a fish starts the recovery ease in the same call; a recolour (item_changed with the same
## catalog id, position, rotation and scale) changes nothing (same obstacle set, identical fish
## trajectories); a ghost or a drag preview (no command) changes nothing; placement is never refused
## because of a fish; with no item in the model the item catalog is not loaded (ADR 0012 rule 6,
## #30 AC 23); refreshed is emitted once after every handled model signal. Test decisions: FishView
## with manual_stepping, as the #35 view tests do; the read-only seams are get_obstacles() and
## is_recovering(uid) (plan section 2); the expected numbers come from the independent Box oracle of
## fish_item_rig.gd; every command goes through a CommandHistory with the real PlacementRules.

const Api := preload("res://tests/helpers/fish_api.gd")
const FishRig := preload("res://tests/helpers/fish_view_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const Swim := preload("res://tests/helpers/fish_swim_api.gd")
const Factory := preload("res://tests/helpers/factory.gd")
const PlacementRig := preload("res://tests/helpers/placement_rig.gd")
const PlacementSession := preload("res://tests/helpers/placement_session.gd")

const STEP := 1.0 / 60.0
const CORY_UID := "f1000006"
const FISH_SECONDS := 10.0
const TINT := Color(0.2, 0.5, 0.8)

var _history: CommandHistory = null
var _rules: PlacementRules = null
var _session: PlacementSession = null
var _refreshed: int = 0


func before_test() -> void:
	_history = CommandHistory.new()
	_rules = PlacementRules.new(
		TankCatalog.load_dir(),
		ItemCatalogSource.from_catalog(ItemRig.catalog()),
		SubstrateCatalog.load_dir()
	)
	_refreshed = 0


func after_test() -> void:
	PlacementRig.close(_session)
	_session = null


func _count_refresh() -> void:
	_refreshed += 1


func _open(source: AquariumModel = null) -> FishRig.Rig:
	var model: AquariumModel = source if source != null else FishRig.trio(FishRig.LARGE)
	var rig: FishRig.Rig = FishRig.open(self, model)
	assert_object(rig.view).override_failure_message("FishView is missing").is_not_null()
	if rig.view == null:
		return null
	var seams: bool = rig.view.has_method("get_obstacles") and rig.view.has_method("is_recovering")
	(
		assert_bool(seams)
		. override_failure_message(
			"FishView has no get_obstacles() or is_recovering(uid) (plan section 2)"
		)
		. is_true()
	)
	return rig if seams else null


func _surface() -> Callable:
	return Rig.flat_surface(Rig.LARGE)


func _item(
	uid: String, id: StringName, x: float, z: float, rotation: float = 0.0, item_scale: float = 1.0
) -> PlacedItem:
	return Factory.item(uid, id, Vector3(x, 0.0, z), rotation, item_scale)


func _place(model: AquariumModel, item: PlacedItem) -> bool:
	return _history.execute(PlaceItemCommand.new(model, item, _rules))


func _obstacles(rig: FishRig.Rig) -> Object:
	return rig.view.call("get_obstacles") as Object


## True when the obstacle set of the view holds exactly the boxes of `items` in order.
func _matches(rig: FishRig.Rig, items: Array[PlacedItem], label: String) -> void:
	var obstacles: Object = _obstacles(rig)
	assert_object(obstacles).override_failure_message(label + ": no obstacle set").is_not_null()
	if obstacles == null:
		return
	assert_int(int(obstacles.call("size"))).override_failure_message(label + ": size").is_equal(
		items.size()
	)
	if int(obstacles.call("size")) != items.size():
		return
	for index: int in items.size():
		var box: ItemRig.Box = ItemRig.item_box(items[index], _surface())
		var made: Object = obstacles.call("get_at", index) as Object
		var tiny: Vector2 = Vector2(1e-6, 1e-6)
		(
			assert_vector(made.get("centre"))
			. override_failure_message(label + ": centre")
			. is_equal_approx(box.centre, tiny)
		)
		(
			assert_vector(made.get("half_size"))
			. override_failure_message(label + ": half")
			. is_equal_approx(box.half, tiny)
		)
		(
			assert_float(float(made.get("angle")))
			. override_failure_message(label + ": angle")
			. is_equal_approx(box.angle, 1e-6)
		)
		(
			assert_float(float(made.get("top_m")))
			. override_failure_message(label + ": top")
			. is_equal_approx(box.top, 1e-6)
		)


func test_168_a_placed_item_reaches_the_obstacles_and_refreshed_fires_once() -> void:
	var rig: FishRig.Rig = _open()
	if rig == null:
		return
	rig.view.connect("refreshed", _count_refresh)
	var item: PlacedItem = _item("a1000001", ItemRig.STONE, 0.2, 0.05, 25.0, 1.5)
	assert_bool(_place(rig.model, item)).is_true()
	_matches(rig, [item], "after place")
	assert_int(_refreshed).override_failure_message("refreshed once per item signal").is_equal(1)
	var second: PlacedItem = _item("a1000002", ItemRig.BRANCH, -0.2, -0.1, 10.0)
	assert_bool(_place(rig.model, second)).is_true()
	_matches(rig, [item, second], "after the second place")
	assert_int(_refreshed).is_equal(2)


func test_168_a_moved_and_a_rotated_item_reach_the_obstacles() -> void:
	var item: PlacedItem = _item("a1000003", ItemRig.BRANCH, 0.2, 0.05)
	var model: AquariumModel = FishRig.trio(FishRig.LARGE)
	assert_bool(_place(model, item)).is_true()
	var rig: FishRig.Rig = _open(model)
	if rig == null:
		return
	_matches(rig, [item], "item present at setup")
	var move: TransformItemCommand = TransformItemCommand.new(
		model, item.uid, Vector3(-0.15, 0.0, 0.0), 0.0, _rules
	)
	assert_bool(_history.execute(move)).is_true()
	var moved: PlacedItem = model.get_item(item.uid)
	_matches(rig, [moved], "after move")
	var turn: TransformItemCommand = TransformItemCommand.new(
		model, item.uid, moved.position, 90.0, _rules
	)
	assert_bool(_history.execute(turn)).is_true()
	_matches(rig, [model.get_item(item.uid)], "after rotate")


func test_168_a_deleted_item_leaves_the_obstacles() -> void:
	var item: PlacedItem = _item("a1000004", ItemRig.STONE, 0.2, 0.0)
	var model: AquariumModel = FishRig.trio(FishRig.LARGE)
	assert_bool(_place(model, item)).is_true()
	var rig: FishRig.Rig = _open(model)
	if rig == null:
		return
	assert_bool(_history.execute(DeleteItemCommand.new(model, item.uid))).is_true()
	assert_bool(bool(_obstacles(rig).call("is_empty"))).is_true()


func test_168_undo_and_redo_of_a_place_and_of_a_delete_reach_the_obstacles() -> void:
	var rig: FishRig.Rig = _open()
	if rig == null:
		return
	var item: PlacedItem = _item("a1000005", ItemRig.AMPHORA, 0.25, -0.05, 10.0)
	assert_bool(_place(rig.model, item)).is_true()
	assert_bool(_history.undo()).is_true()
	(
		assert_bool(bool(_obstacles(rig).call("is_empty")))
		. override_failure_message("undo of place")
		. is_true()
	)
	assert_bool(_history.redo()).is_true()
	_matches(rig, [item], "redo of place")
	assert_bool(_history.execute(DeleteItemCommand.new(rig.model, item.uid))).is_true()
	assert_bool(bool(_obstacles(rig).call("is_empty"))).override_failure_message("delete").is_true()
	assert_bool(_history.undo()).is_true()
	_matches(rig, [item], "undo of delete (item_added)")
	assert_bool(_history.redo()).is_true()
	(
		assert_bool(bool(_obstacles(rig).call("is_empty")))
		. override_failure_message("redo of delete")
		. is_true()
	)


func test_168_a_model_reset_rebuilds_the_layout_from_the_model() -> void:
	var rig: FishRig.Rig = _open()
	if rig == null:
		return
	var other: AquariumModel = FishRig.trio(FishRig.LARGE)
	var first: PlacedItem = _item("a1000006", ItemRig.STONE, 0.3, 0.1)
	var second: PlacedItem = _item("a1000007", ItemRig.BRANCH, -0.3, -0.1, 45.0)
	other.apply_insert_item(first, 0)
	other.apply_insert_item(second, 1)
	rig.model.reset_from(other)
	_matches(rig, [first, second], "after model_reset")
	var empty: AquariumModel = FishRig.trio(FishRig.LARGE)
	rig.model.reset_from(empty)
	(
		assert_bool(bool(_obstacles(rig).call("is_empty")))
		. override_failure_message("reset to none")
		. is_true()
	)


func test_168_an_item_committed_on_a_fish_starts_the_ease_and_the_fish_leaves_it() -> void:
	var model: AquariumModel = FishRig.model(
		FishRig.LARGE, FishRig.SAND, [FishRig.fish(CORY_UID, Api.CORY)]
	)
	var rig: FishRig.Rig = FishRig.open(self, model)
	if rig.view == null:
		assert_bool(false).override_failure_message("FishView is missing").is_true()
		return
	var node: Node3D = FishRig.node_of(rig, CORY_UID)
	var at: Vector3 = node.position
	var item: PlacedItem = _item(
		"a1000008", ItemRig.AMPHORA, clampf(at.x, -0.45, 0.45), clampf(at.z, -0.15, 0.15)
	)
	var box: ItemRig.Box = ItemRig.item_box(item, _surface())
	(
		assert_bool(box.inside(at))
		. override_failure_message("fixture: the amphora must stand on the bottom fish at %s" % at)
		. is_true()
	)
	if not box.inside(at):
		return
	(
		assert_bool(rig.view.has_method("is_recovering"))
		. override_failure_message("FishView has no is_recovering(uid)")
		. is_true()
	)
	if not rig.view.has_method("is_recovering"):
		return
	(
		assert_bool(_place(model, item))
		. override_failure_message("placement is never refused because of a fish")
		. is_true()
	)
	(
		assert_bool(bool(rig.view.call("is_recovering", CORY_UID)))
		. override_failure_message("the ease must start in the call of the change")
		. is_true()
	)
	FishRig.advance(rig, 2.1)
	(
		assert_bool(bool(rig.view.call("is_recovering", CORY_UID)))
		. override_failure_message("still easing after 2 s")
		. is_false()
	)
	assert_bool(box.inside(FishRig.node_of(rig, CORY_UID).position)).is_false()


func test_168_a_fish_elsewhere_is_not_eased_by_a_new_item() -> void:
	var rig: FishRig.Rig = _open()
	if rig == null:
		return
	var item: PlacedItem = _item("a1000009", ItemRig.STONE, 0.42, 0.15)
	var box: ItemRig.Box = ItemRig.item_box(item, _surface())
	for entry: FishInstance in rig.model.get_fish_list():
		if box.inside(FishRig.node_of(rig, entry.uid).position):
			(
				assert_bool(false)
				. override_failure_message("fixture: a fish is under the item")
				. is_true()
			)
			return
	assert_bool(_place(rig.model, item)).is_true()
	for entry: FishInstance in rig.model.get_fish_list():
		assert_bool(bool(rig.view.call("is_recovering", entry.uid))).is_false()


## Two identical scenes: the trio in the large tank and an amphora; `tint` colours the item after
## 3 s in the first. Returns every node position of every step.
func _trajectory(tint: bool) -> Dictionary:
	var model: AquariumModel = FishRig.trio(FishRig.LARGE)
	var item: PlacedItem = _item("a100000a", ItemRig.AMPHORA, 0.1, 0.0)
	model.apply_insert_item(item, 0)
	var rig: FishRig.Rig = _open(model)
	if rig == null:
		return {}
	var obstacles_before: Object = _obstacles(rig)
	var series: Dictionary = {}
	var uids: Array[String] = ["f1000001", "f1000003", "f1000006"]
	for uid: String in uids:
		series[uid] = PackedVector3Array()
	var recovered: bool = false
	for index: int in roundi(FISH_SECONDS / STEP):
		if tint and index == roundi(3.0 / STEP):
			var recolour: RecolourItemCommand = RecolourItemCommand.new(model, item.uid, true, TINT)
			assert_bool(_history.execute(recolour)).is_true()
			(
				assert_bool(_obstacles(rig) == obstacles_before)
				. override_failure_message("a recolour must keep the same obstacle set")
				. is_true()
			)
		rig.view.call("advance", STEP)
		for uid: String in uids:
			(series[uid] as PackedVector3Array).append(FishRig.node_of(rig, uid).position)
			if tint and index >= roundi(3.0 / STEP) and bool(rig.view.call("is_recovering", uid)):
				recovered = true
	return {"series": series, "recovered": recovered}


func test_168_a_recolour_moves_no_fish_and_leaves_the_trajectories_identical() -> void:
	var plain: Dictionary = _trajectory(false)
	var tinted: Dictionary = _trajectory(true)
	if plain.is_empty() or tinted.is_empty():
		return
	(
		assert_bool(bool(tinted["recovered"]))
		. override_failure_message("a recolour started a recovery")
		. is_false()
	)
	var plain_series: Dictionary = plain["series"]
	var tinted_series: Dictionary = tinted["series"]
	for uid: String in plain_series:
		var one: PackedVector3Array = plain_series[uid]
		var two: PackedVector3Array = tinted_series[uid]
		assert_int(one.size()).is_equal(two.size())
		for index: int in one.size():
			if one[index] != two[index]:
				(
					assert_vector(two[index])
					. override_failure_message(
						"%s differs at step %d after the recolour" % [uid, index]
					)
					. is_equal(one[index])
				)
				break


func test_168_the_ghost_and_a_drag_over_a_fish_change_nothing_until_a_command_commits() -> void:
	var model: AquariumModel = PlacementRig.model()
	model.apply_insert_fish(Factory.fish(CORY_UID, &"bronze_corydoras"), 0)
	_session = await PlacementRig.open(self, model)
	if _session.placement == null:
		assert_bool(false).override_failure_message("the room has no Placement child").is_true()
		return
	var view: Node = _session.room.get_node_or_null("Fish")
	assert_object(view).override_failure_message("the room has no Fish child").is_not_null()
	if view == null:
		return
	var seams: bool = view.has_method("get_obstacles") and view.has_method("is_recovering")
	assert_bool(seams).override_failure_message("FishView lacks the read-only seams").is_true()
	if not seams:
		return
	_session.pick(PlacementRig.AMPHORA)
	for index: int in 12:
		_session.move(_session.screen_of(-0.2 + 0.035 * index, 0.0))
		_session.step(0.1)
		await _session.frame()
	assert_bool(_session.ghost_shown()).override_failure_message("fixture: no ghost").is_true()
	assert_int(model.get_item_count()).is_equal(0)
	(
		assert_bool(bool((view.call("get_obstacles") as Object).call("is_empty")))
		. override_failure_message("the ghost changed the obstacles")
		. is_true()
	)
	(
		assert_bool(bool(view.call("is_recovering", CORY_UID)))
		. override_failure_message("the ghost started a recovery")
		. is_false()
	)


func test_168_with_no_item_in_the_model_the_item_catalog_is_not_loaded() -> void:
	var source: ItemCatalogSource = ItemCatalogSource.new()
	var model: AquariumModel = FishRig.trio(FishRig.LARGE)
	var host: Node3D = Node3D.new()
	add_child(host)
	auto_free(host)
	var script: GDScript = Api.script_of(Api.VIEW_PATH)
	(
		assert_int(Swim.argument_count(Api.VIEW_PATH, "setup"))
		. override_failure_message("FishView.setup has no trailing items argument (plan section 2)")
		. is_greater_equal(6)
	)
	if Swim.argument_count(Api.VIEW_PATH, "setup") < 6:
		return
	var view: Node3D = script.new() as Node3D
	view.set("manual_stepping", true)
	host.add_child(view)
	view.call(
		"setup", model, TankCatalog.load_dir(), SubstrateCatalog.load_dir(), null, null, source
	)
	for _index: int in 120:
		view.call("advance", STEP)
	(
		assert_int(source.get_load_count())
		. override_failure_message("the item catalog was loaded with no item in the model")
		. is_equal(0)
	)
	model.apply_insert_item(_item("a100000b", ItemRig.STONE, 0.3, 0.1), 0)
	(
		assert_int(source.get_load_count())
		. override_failure_message("the first item must load the catalog once")
		. is_equal(1)
	)
	assert_bool(bool((view.call("get_obstacles") as Object).call("is_empty"))).is_false()
