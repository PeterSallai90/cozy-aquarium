extends GdUnitTestSuite
## #168 the long item runs (owner: developer; BA decisions Q3 and Q4, ADR 0016): in the large tank
## with the seeded layout of 10 catalog items (seed 4242, valid under #33), one species per run,
## 8 neon tetras, 6 bronze corydoras or 4 angelfish swim for 10 simulated minutes at 1/60 s while a
## seeded script changes one item every 30 s through model commands (add, move, rotate, delete in
## turn, one undo and one redo of an item change), and no fish centre is inside an item box for more
## than 0.25 s in one go (the longest continuous run per fish, checked at every step; fish in the
## recovery ease are exempt and their run restarts at 0 when the ease ends). All smoothness caps of
## #35 hold on every step and the motion stays calm and balanced (the idle share and the cruise
## speed of the population within the #35 global bounds, each widened by 20 percent as the #35
## feel tests widen the single fish). The same setup runs for 60 s at 1/30 and 1/144 s. Test
## decisions: the runs are simulated once and cached (fish_item_runs.gd); the hard limits are
## checked without the band; the 100-item layout and its small-tank smoke are #171. Fixture (BA
## decisions of #168): every fish starts in the main connected area of its species, and every
## change of the script keeps it so (fish_item_fixture.gd, test_fish_items_layout.gd); no fish is
## exempt from any check above.

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const FishApi := preload("res://tests/helpers/fish_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const Runs := preload("res://tests/helpers/fish_item_runs.gd")

const TEN_MINUTES_S := 600.0
const SIXTY_S := 60.0
const SLOW_STEP := 1.0 / 30.0
const FAST_STEP := 1.0 / 144.0
const GLOBAL_IDLE := Vector2(0.15, 0.45)
const CRUISE_MEAN := Vector2(0.35, 0.60)
## The one threshold change of the branch (BA decision of 2026-12-02 on #168, owner decision of
## 2026-12-03 "lower the limit for now"; ADR 0016 Amendment 5): the cruise bound of the decorated
## 10-item run is per species. Angelfish measure 0.207 to 0.239 there because they cannot pass over
## most items (designed behaviour), so their mean is held to 0.15 to 0.72 and each single fish to
## 0.12 to 0.86 (the #35 single-fish bound widened by 20 percent). Neon tetra and bronze corydoras
## keep the bound above (0.28 to 0.72), unchanged.
const ANGEL_CRUISE_MEAN := Vector2(0.15, 0.72)
const ANGEL_CRUISE_SINGLE := Vector2(0.12, 0.86)
const WIDEN_LOW := 0.8
const WIDEN_HIGH := 1.2
const CHANGES_IN_TEN_MINUTES := 19


func _run(id: StringName, seconds: float, step: float) -> Dictionary:
	assert_bool(ItemApi.available()).override_failure_message(ItemApi.missing_message()).is_true()
	var run: Dictionary = Runs.run(id, seconds, step)
	(
		assert_bool(bool(run.get("ok", false)))
		. override_failure_message("the run could not start: %s" % run.get("fixture", ""))
		. is_true()
	)
	return run


func _check_run(run: Dictionary, label: String) -> void:
	if not bool(run.get("ok", false)):
		return
	var longest: PackedFloat64Array = run["longest_inside"]
	for fish: int in longest.size():
		(
			assert_float(longest[fish])
			. override_failure_message(
				"%s: fish %d was inside an item for %.2f s in one go" % [label, fish, longest[fish]]
			)
			. is_less_equal(ItemRig.INSIDE_LIMIT_S)
		)
	var clipped: PackedInt32Array = run["clipped"]
	var margins: PackedFloat64Array = run["worst_margin"]
	for fish: int in clipped.size():
		(
			assert_int(clipped[fish])
			. override_failure_message(
				(
					"%s: fish %d clipped an item top in %d steps, lowest %.4f m above it"
					% [label, fish, clipped[fish], margins[fish]]
				)
			)
			. is_equal(0)
		)
	var overs: ItemRig.Overs = run["over"]
	(
		assert_int(overs.entries)
		. override_failure_message(
			"%s: a fish swam over an item it cannot pass: %s" % [label, overs.report()]
		)
		. is_equal(0)
	)
	var grown: ItemRig.Grown = run["grown"]
	assert_int(grown.frozen).override_failure_message("%s: %s" % [label, grown.report()]).is_equal(
		0
	)
	var smooth: Rig.Smooth = run["smooth"]
	(
		assert_int(smooth.total())
		. override_failure_message("%s: a cap broke: %s" % [label, smooth.report()])
		. is_equal(0)
	)
	var limits: Rig.Limits = run["limits"]
	(
		assert_int(limits.total())
		. override_failure_message("%s: a hard limit broke: %s" % [label, limits.report()])
		. is_equal(0)
	)
	assert_int(int(run["items"])).override_failure_message(label + ": items left").is_greater_equal(
		Runs.MIN_ITEMS
	)


func _check_ten_minutes(id: StringName) -> void:
	var run: Dictionary = _run(id, TEN_MINUTES_S, Rig.STEP)
	_check_run(run, "%s 10 min" % id)
	if not bool(run.get("ok", false)):
		return
	(
		assert_int(int(run["changes"]))
		. override_failure_message("the script made too few changes")
		. is_greater_equal(CHANGES_IN_TEN_MINUTES)
	)
	assert_bool(bool(run["undone"])).override_failure_message("the undo did not run").is_true()
	assert_bool(bool(run["redone"])).override_failure_message("the redo did not run").is_true()
	var idle: float = Rig.mean(run["idle_share"])
	(
		assert_float(idle)
		. override_failure_message("%s idle share %.3f out of the balanced bounds" % [id, idle])
		. is_between(GLOBAL_IDLE.x * WIDEN_LOW, GLOBAL_IDLE.y * WIDEN_HIGH)
	)
	var cruise: float = Rig.mean(run["cruise_fraction"])
	var cruise_low: float = CRUISE_MEAN.x * WIDEN_LOW
	var cruise_high: float = CRUISE_MEAN.y * WIDEN_HIGH
	if id == FishApi.ANGEL:
		cruise_low = ANGEL_CRUISE_MEAN.x
		cruise_high = ANGEL_CRUISE_MEAN.y
		var singles: PackedFloat64Array = run["cruise_fraction"]
		for fish: int in singles.size():
			(
				assert_float(singles[fish])
				. override_failure_message(
					(
						"%s fish %d cruise speed %.3f out of the single-fish bound"
						% [id, fish, singles[fish]]
					)
				)
				. is_between(ANGEL_CRUISE_SINGLE.x, ANGEL_CRUISE_SINGLE.y)
			)
	(
		assert_float(cruise)
		. override_failure_message("%s cruise speed %.3f out of the balanced bounds" % [id, cruise])
		. is_between(cruise_low, cruise_high)
	)


func test_168_the_seeded_layout_has_10_valid_items_and_is_the_same_every_time() -> void:
	var setup: Rig.Setup = Rig.open(Rig.LARGE, [])
	if setup == null:
		assert_bool(false).override_failure_message("the steering classes are missing").is_true()
		return
	var first: Runs.Layout = Runs.Layout.new(setup, Runs.LAYOUT_SEED)
	var second: Runs.Layout = Runs.Layout.new(setup, Runs.LAYOUT_SEED)
	first.fill(Runs.ITEMS)
	second.fill(Runs.ITEMS)
	assert_int(first.model.get_item_count()).is_equal(Runs.ITEMS)
	for index: int in Runs.ITEMS:
		var one: PlacedItem = first.model.get_item_at(index)
		var two: PlacedItem = second.model.get_item_at(index)
		assert_str(String(one.catalog_id)).is_equal(String(two.catalog_id))
		assert_vector(one.position).is_equal(two.position)
		assert_float(one.rotation_y).is_equal(two.rotation_y)
		assert_bool(first.rules.allows(first.model, one, one)).is_true()


func test_168_neon_tetras_never_sit_inside_an_item_for_10_minutes_of_item_changes() -> void:
	_check_ten_minutes(FishApi.NEON)


func test_168_corydoras_never_sit_inside_an_item_for_10_minutes_of_item_changes() -> void:
	_check_ten_minutes(FishApi.CORY)


func test_168_angelfish_never_sit_inside_an_item_for_10_minutes_of_item_changes() -> void:
	_check_ten_minutes(FishApi.ANGEL)


func test_168_the_item_runs_hold_for_every_species_at_1_30() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		var run: Dictionary = _run(id, SIXTY_S, SLOW_STEP)
		_check_run(run, "%s 60 s at 1/30" % id)
		if bool(run.get("ok", false)):
			assert_int(int(run["changes"])).is_greater_equal(1)


func test_168_the_item_runs_hold_for_every_species_at_1_144() -> void:
	for id: StringName in ItemRig.REFERENCE_IDS:
		var run: Dictionary = _run(id, SIXTY_S, FAST_STEP)
		_check_run(run, "%s 60 s at 1/144" % id)
		if bool(run.get("ok", false)):
			assert_int(int(run["changes"])).is_greater_equal(1)
