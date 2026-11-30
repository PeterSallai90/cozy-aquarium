extends RefCounted
## The seeded item layout and the long item runs of the #168 tests, each (species, step, seconds)
## simulated exactly once per suite and cached in a static (as fish_swim_runs.gd does for #35).
##
## Layout (BA decisions Q3 and Q4, seed 4242): 10 catalog items (river stone, driftwood branch,
## clay amphora) at scale 1 in the large tank, valid under #33 by rejection sampling with the real
## PlacementRules, placed through the model commands. Every 30 simulated seconds a seeded script
## changes one item through a command (add, move, rotate, delete in turn), and the 10th change is
## an undo and the 11th a redo of an item change. Every change goes to the fish the way FishView
## does it: the obstacle set of the model items is built again and, when its shape changed, handed
## to FishSwimSim.set_obstacles before the next step.
##
## Fish per run (acceptance criteria): 8 neon tetras, 6 bronze corydoras or 4 angelfish, the uids
## from the #35 generator (seed 12345), the steering random source seeded 777. Measures: the longest
## continuous time per fish with the centre inside an item box while not in the recovery ease, the
## entries onto the footprint of an item the species may not pass over (never over, outside the
## recovery ease and the step of a change), the smoothness checker of #35 on every step, the hard
## limits on every step, and the idle share and
## cruise speed of the population (the #35 balanced-motion yardsticks). Test helper only.

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const FishApi := preload("res://tests/helpers/fish_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const ViewRig := preload("res://tests/helpers/fish_view_rig.gd")
const Checks := preload("res://tests/helpers/fish_item_checks.gd")

const LAYOUT_SEED: int = 4242
const CHANGE_SEED: int = 4243
const ITEMS: int = 10
const CHANGE_EVERY_S: float = 30.0
const SETTLE_S: float = 30.0
const UNDO_AT: int = 10
const REDO_AT: int = 11
const MAX_DRAWS: int = 400
const MIN_ITEMS: int = 5
const COLOUR := Color(0.9, 0.8, 0.7)
const GROUP_SIZE: Dictionary[StringName, int] = {
	FishApi.NEON: 8,
	FishApi.CORY: 6,
	FishApi.ANGEL: 4,
}

static var _cache: Dictionary = {}


## The model, the commands and the obstacle bookkeeping of one run.
class Layout:
	extends RefCounted
	var model: AquariumModel = null
	var history: CommandHistory = CommandHistory.new()
	var rules: PlacementRules = null
	var catalog: ItemCatalog = null
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	var setup: Rig.Setup = null
	var boxes: Array[ItemRig.Box] = []
	var current: Object = null
	## The uids of the items whose box is new or different since the last push.
	var changed: Array[String] = []
	var uids: Array[String] = []
	var used: int = 0
	var changes: int = 0
	var undone: bool = false
	var redone: bool = false

	func _init(for_setup: Rig.Setup, seed_value: int, tank: StringName = Rig.LARGE) -> void:
		setup = for_setup
		model = ViewRig.model(tank, Rig.SAND)
		catalog = ItemRig.catalog()
		rules = PlacementRules.new(
			TankCatalog.load_dir(),
			ItemCatalogSource.from_catalog(catalog),
			SubstrateCatalog.load_dir()
		)
		random.seed = seed_value
		uids = Rig.uids(ITEMS + 60, seed_value)

	## A candidate item with a random catalog id, position and rotation (scale 1).
	func draw(uid: String) -> PlacedItem:
		var ids: Array[StringName] = [ItemRig.STONE, ItemRig.BRANCH, ItemRig.AMPHORA]
		var item: PlacedItem = PlacedItem.new()
		item.uid = uid
		item.catalog_id = ids[random.randi() % ids.size()]
		item.position = Vector3(random.randf_range(-0.5, 0.5), 0.0, random.randf_range(-0.2, 0.2))
		item.rotation_y = random.randf_range(0.0, 360.0)
		return item

	func add() -> bool:
		for _draw: int in MAX_DRAWS:
			var item: PlacedItem = draw(uids[used])
			if rules.allows(model, item, null):
				used += 1
				return history.execute(PlaceItemCommand.new(model, item, rules))
		return false

	func fill(count: int) -> void:
		for _index: int in count:
			add()

	func move(turn_only: bool) -> bool:
		var before: PlacedItem = model.get_item_at(random.randi() % model.get_item_count())
		for _draw: int in MAX_DRAWS:
			var candidate: PlacedItem = draw(before.uid)
			var position: Vector3 = before.position if turn_only else candidate.position
			candidate.position = position
			candidate.catalog_id = before.catalog_id
			if not rules.allows(model, candidate, before):
				continue
			var command: TransformItemCommand = TransformItemCommand.new(
				model, before.uid, position, candidate.rotation_y, rules
			)
			return history.execute(command)
		return false

	func delete() -> bool:
		if model.get_item_count() <= MIN_ITEMS:
			return false
		var victim: PlacedItem = model.get_item_at(random.randi() % model.get_item_count())
		return history.execute(DeleteItemCommand.new(model, victim.uid))

	## The k-th change of the script (1 based): add, move, rotate, delete in turn; the 10th is an
	## undo and the 11th a redo.
	func change(k: int) -> bool:
		changes += 1
		if k == UNDO_AT:
			undone = history.undo()
			return undone
		if k == REDO_AT:
			redone = history.redo()
			return redone
		match (k - 1) % 4:
			0:
				return add()
			1:
				return move(false)
			2:
				return move(true)
		return delete()

	## What FishView does after an item signal: the new set goes to the simulation when its shape
	## changed. The oracle boxes are built again from the model, independently of production.
	func push() -> void:
		var before: Array[ItemRig.Box] = boxes
		boxes = ItemRig.item_boxes(model.get_items(), setup.surface)
		changed = []
		for box: ItemRig.Box in boxes:
			var same: bool = false
			for old: ItemRig.Box in before:
				if (
					old.uid == box.uid
					and old.centre.is_equal_approx(box.centre)
					and old.half.is_equal_approx(box.half)
					and is_equal_approx(old.angle, box.angle)
					and is_equal_approx(old.top, box.top)
				):
					same = true
					break
			if not same:
				changed.append(box.uid)
		var fresh: Object = ItemApi.from_items(model.get_items(), catalog, setup.surface)
		if fresh == null:
			return
		if current != null and bool(current.call("same_shape", fresh)):
			return
		current = fresh
		ItemApi.set_obstacles(setup.sim, fresh)


## The metrics of the run of `id` for `seconds` at `step` ({"ok": false} while a class is missing).
static func run(id: StringName, seconds: float, step: float) -> Dictionary:
	var key: String = "%s/%d/%d" % [id, roundi(seconds), roundi(1.0 / step)]
	if not _cache.has(key):
		_cache[key] = _run(id, seconds, step, true)
	return _cache[key]


## The no-item control of a run: the same fish, seeds and length, no item and no change (ADR 0016
## Amendment 2: the vertical checks must hold on it first).
static func control(id: StringName, seconds: float, step: float) -> Dictionary:
	var key: String = "control/%s/%d/%d" % [id, roundi(seconds), roundi(1.0 / step)]
	if not _cache.has(key):
		_cache[key] = _run(id, seconds, step, false)
	return _cache[key]


static func _run(id: StringName, seconds: float, step: float, with_items: bool) -> Dictionary:
	var started: int = Time.get_ticks_msec()
	var setup: Rig.Setup = Rig.open(Rig.LARGE, Rig.crowd(id, GROUP_SIZE[id]))
	if setup == null or not ItemApi.available():
		return {"ok": false}
	var layout: Layout = Layout.new(setup, LAYOUT_SEED)
	if with_items:
		layout.fill(ITEMS)
	layout.random.seed = CHANGE_SEED
	layout.push()
	var count: int = setup.members.size()
	var obs: Rig.Observer = Rig.Observer.new(setup)
	var smooth: Rig.Smooth = Rig.Smooth.new(setup.members)
	var limits: Rig.Limits = Rig.Limits.new(setup)
	var vertical: Checks.Vertical = Checks.Vertical.new(setup.members)
	var run_s: PackedFloat64Array = PackedFloat64Array()
	var longest: PackedFloat64Array = PackedFloat64Array()
	var clipped: PackedInt32Array = PackedInt32Array()
	var worst_margin: PackedFloat64Array = PackedFloat64Array()
	var cruise_sum: PackedFloat64Array = PackedFloat64Array()
	var cruise_steps: PackedInt32Array = PackedInt32Array()
	var idle_steps: PackedInt32Array = PackedInt32Array()
	var counted: PackedInt32Array = PackedInt32Array()
	run_s.resize(count)
	longest.resize(count)
	clipped.resize(count)
	worst_margin.resize(count)
	worst_margin.fill(INF)
	cruise_sum.resize(count)
	cruise_steps.resize(count)
	idle_steps.resize(count)
	counted.resize(count)
	var idle_mode: int = Api.mode_id("IDLE")
	var cruise_mode: int = Api.mode_id("CRUISE")
	var total_steps: int = roundi(seconds / step)
	var settle_steps: int = roundi(SETTLE_S / step)
	var change_steps: int = roundi(CHANGE_EVERY_S / step)
	var k: int = 0
	## C2 exemption: a fish whose centre lies over an item changed in this step, below top + 0.9
	## vertical radius, is not counted against that item until it first reaches that height or
	## leaves the footprint, for at most EASE_LIMIT_S (the recovery limit).
	var exempt: Array[Dictionary] = []
	for _fish: int in count:
		exempt.append({})
	var just_changed: bool = false
	var overs: ItemRig.Overs = ItemRig.Overs.new(count)
	var blocked: Dictionary = {}
	for index: int in total_steps:
		just_changed = false
		if with_items and index > 0 and index % change_steps == 0:
			k += 1
			layout.change(k)
			layout.push()
			just_changed = true
		setup.sim.call("step", step)
		var time: float = (index + 1) * step
		obs.read()
		if index == 0 or just_changed:
			blocked = ItemRig.blocked_uids(setup, setup.members[0])
		smooth.check(obs, time, step)
		vertical.check(obs, time, step)
		limits.check(obs, time, false)
		for fish: int in count:
			var hit: bool = false
			var at: Vector3 = obs.position[fish]
			var wanted: float = ItemRig.CLEARANCE_FRACTION * ItemRig.radius_v(setup.members[fish])
			var spared: Dictionary = exempt[fish]
			overs.read(
				fish,
				at,
				obs.recovering[fish] != 0,
				layout.boxes,
				blocked,
				just_changed or index == 0,
				time
			)
			for box: ItemRig.Box in layout.boxes:
				var over: bool = box.plan_inside(at.x, at.z)
				if just_changed and over and at.y < box.top + wanted and box.uid in layout.changed:
					spared[box.uid] = time + ItemRig.EASE_LIMIT_S
				if not spared.has(box.uid):
					continue
				if not over or at.y >= box.top + wanted or time > float(spared[box.uid]):
					spared.erase(box.uid)
			if obs.recovering[fish] == 0:
				for box: ItemRig.Box in layout.boxes:
					if spared.has(box.uid):
						continue
					if box.inside(at):
						hit = true
						break
			if obs.recovering[fish] == 0:
				for box: ItemRig.Box in layout.boxes:
					if spared.has(box.uid):
						continue
					if box.plan_inside(at.x, at.z):
						var margin: float = at.y - box.top
						worst_margin[fish] = minf(worst_margin[fish], margin)
						if margin < wanted:
							clipped[fish] += 1
			if hit:
				run_s[fish] += step
				longest[fish] = maxf(longest[fish], run_s[fish])
			else:
				run_s[fish] = 0.0
			if index < settle_steps:
				continue
			counted[fish] += 1
			if obs.mode[fish] == idle_mode:
				idle_steps[fish] += 1
			elif obs.mode[fish] == cruise_mode:
				cruise_steps[fish] += 1
				cruise_sum[fish] += obs.speed[fish] / setup.members[fish].top
	var idle_share: PackedFloat64Array = PackedFloat64Array()
	var cruise_fraction: PackedFloat64Array = PackedFloat64Array()
	for fish: int in count:
		idle_share.append(float(idle_steps[fish]) / maxf(float(counted[fish]), 1.0))
		var cruising: int = cruise_steps[fish]
		cruise_fraction.append(0.0 if cruising == 0 else cruise_sum[fish] / cruising)
	var result: Dictionary = {
		"ok": true,
		"id": id,
		"step": step,
		"setup": setup,
		"count": count,
		"items": layout.model.get_item_count(),
		"changes": layout.changes,
		"undone": layout.undone,
		"redone": layout.redone,
		"longest_inside": longest,
		"clipped": clipped,
		"worst_margin": worst_margin,
		"idle_share": idle_share,
		"cruise_fraction": cruise_fraction,
		"smooth": smooth,
		"limits": limits,
		"vertical": vertical,
		"over": overs,
	}
	result["wall_ms"] = Time.get_ticks_msec() - started
	print(
		(
			"FishItemRuns %s %d s at 1/%d s: %d ms"
			% [id, roundi(seconds), roundi(1.0 / step), result["wall_ms"]]
		)
	)
	return result
