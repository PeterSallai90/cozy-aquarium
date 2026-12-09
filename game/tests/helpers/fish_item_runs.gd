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
const Fixture := preload("res://tests/helpers/fish_item_fixture.gd")

const LAYOUT_SEED: int = 4242
const CHANGE_SEED: int = 4243
const ITEMS: int = 10
const CHANGE_EVERY_S: float = 30.0
const SETTLE_S: float = 30.0
const UNDO_AT: int = 10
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
	var undo_at: int = 0
	## The fixture rules (null for a layout without checks): the free space of the species now, the
	## fish positions at the time of a change and the candidates the checks turned down.
	var guard: Fixture = null
	var now: Fixture.Plan = null
	var fish: PackedVector3Array = PackedVector3Array()
	var rejected: int = 0
	var reasons: Dictionary = {}
	var _pending: Fixture.Plan = null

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

	func guard_with(fixture: Fixture) -> void:
		guard = fixture
		now = fixture.plan(model.get_items())

	## True when the step to `after_items` keeps the fixture rules (always true without a guard).
	## A turned down candidate is counted and drawn again from the same seed by the caller.
	func _accepts(after_items: Array[PlacedItem], moved: Array[String]) -> bool:
		if guard == null:
			return true
		var after: Fixture.Plan = guard.plan(after_items)
		var reason: String = guard.accept(now, after, moved, fish)
		if reason != "":
			rejected += 1
			var key: String = reason.substr(0, 24)
			reasons[key] = int(reasons.get(key, 0)) + 1
			return false
		_pending = after
		return true

	func _commit() -> void:
		if guard != null:
			now = _pending

	func _items_with(candidate: PlacedItem, replace_uid: String) -> Array[PlacedItem]:
		var result: Array[PlacedItem] = []
		for item: PlacedItem in model.get_items():
			if item.uid != replace_uid:
				result.append(item)
		if candidate != null:
			result.append(candidate)
		return result

	func add() -> bool:
		for _draw: int in MAX_DRAWS:
			var item: PlacedItem = draw(uids[used])
			if not rules.allows(model, item, null):
				continue
			var moved: Array[String] = [item.uid]
			if not _accepts(_items_with(item, ""), moved):
				continue
			used += 1
			_commit()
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
			var moved: Array[String] = [before.uid]
			if not _accepts(_items_with(candidate, before.uid), moved):
				continue
			_commit()
			var command: TransformItemCommand = TransformItemCommand.new(
				model, before.uid, position, candidate.rotation_y, rules
			)
			return history.execute(command)
		return false

	func delete() -> bool:
		if model.get_item_count() <= MIN_ITEMS:
			return false
		for _draw: int in MAX_DRAWS:
			var victim: PlacedItem = model.get_item_at(random.randi() % model.get_item_count())
			var moved: Array[String] = []
			if not _accepts(_items_with(null, victim.uid), moved):
				continue
			_commit()
			return history.execute(DeleteItemCommand.new(model, victim.uid))
		return false

	## An undo or a redo of the history, kept only when the result keeps the fixture rules (an undone
	## delete is an add, an undone move a move); otherwise it is taken back.
	func _replay(undo: bool) -> bool:
		var before: Dictionary = {}
		for item: PlacedItem in model.get_items():
			before[item.uid] = item.copy()
		var worked: bool = history.undo() if undo else history.redo()
		if not worked:
			return false
		if guard == null:
			return true
		var moved: Array[String] = []
		for item: PlacedItem in model.get_items():
			var old: PlacedItem = before.get(item.uid) as PlacedItem
			if (
				old == null
				or not old.position.is_equal_approx(item.position)
				or not is_equal_approx(old.rotation_y, item.rotation_y)
			):
				moved.append(item.uid)
		if _accepts(model.get_items(), moved):
			_commit()
			return true
		if undo:
			history.redo()
		else:
			history.undo()
		return false

	## The k-th change of the script (1 based): add, move, rotate, delete in turn; the first step from
	## the 10th on whose undo keeps the fixture rules is an undo (a turned down undo is replaced by
	## a drawn change and tried again), the next step that can be is its redo (a turned down redo
	## leaves the step empty, so the redo stack stays).
	func change(k: int) -> bool:
		changes += 1
		var worked: bool = false
		if not undone and k >= UNDO_AT:
			undone = _replay(true)
			undo_at = k if undone else 0
			worked = undone
		elif undone and not redone and k > undo_at:
			redone = _replay(false)
			return redone
		if worked:
			return true
		return _drawn(k)

	func _drawn(k: int) -> bool:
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


## One run before its first step: the empty-bed setup, the filled layout, the fixture rules and the
## starts of the fish (BA decisions: the 10-item layout stays, the starts are chosen so that every
## fish starts in the main connected area of its species, at least its avoidance radius from every
## item and the glass). `message` is not empty for a fixture error, never an exemption of a fish.
class Prep:
	extends RefCounted
	var message: String = ""
	var setup: Rig.Setup = null
	var layout: Layout = null
	var fixture: Fixture = null
	var plan: Fixture.Plan = null
	var starts: PackedVector3Array = PackedVector3Array()
	var rest: PackedVector3Array = PackedVector3Array()
	var moved: int = 0

	func ok() -> bool:
		return message == "" and setup != null


## The setup of a run of `id`. With items: no fish yet, the layout of LAYOUT_SEED placed and pushed,
## then the fish added at the chosen starts. Without: the fish at their rest poses, no item.
## `count` is the number of fish; 0 (the default) is GROUP_SIZE[id] of the reference species.
static func prepare(id: StringName, with_items: bool, count: int = 0) -> Prep:
	var prep: Prep = Prep.new()
	var specs: Array = Rig.crowd(id, count if count > 0 else GROUP_SIZE[id])
	if not with_items:
		prep.setup = Rig.open(Rig.LARGE, specs)
		if prep.setup == null or not ItemApi.available():
			prep.message = "the steering classes are missing"
			return prep
		prep.layout = Layout.new(prep.setup, LAYOUT_SEED)
		prep.layout.random.seed = CHANGE_SEED
		prep.layout.push()
		return prep
	prep.setup = Rig.open(Rig.LARGE, [])
	if prep.setup == null or not ItemApi.available():
		prep.message = "the steering classes are missing"
		return prep
	var layout: Layout = Layout.new(prep.setup, LAYOUT_SEED)
	layout.fill(ITEMS)
	layout.random.seed = CHANGE_SEED
	layout.push()
	prep.layout = layout
	var members: Array[Rig.Member] = []
	for spec: Dictionary in specs:
		members.append(Rig.member_of(spec["id"], spec["uid"], null, spec["id"], null))
	var fixture: Fixture = Fixture.new(prep.setup, members[0], layout.catalog)
	prep.fixture = fixture
	prep.plan = fixture.plan(layout.model.get_items())
	if layout.model.get_item_count() != ITEMS:
		prep.message = (
			"FIXTURE ERROR: only %d of %d items placed" % [layout.model.get_item_count(), ITEMS]
		)
		return prep
	prep.message = fixture.share_problem(prep.plan)
	if prep.message != "":
		prep.message = "FIXTURE ERROR (seed %d, %s): %s" % [LAYOUT_SEED, id, prep.message]
		return prep
	layout.guard_with(fixture)
	var taken: Array[Vector2] = []
	for index: int in members.size():
		var member: Rig.Member = members[index]
		var pose: Object = Rig.rest_pose(prep.setup, member)
		var rest: Vector3 = pose.get("position") as Vector3
		prep.rest.append(rest)
		var flat: Vector2 = Vector2(rest.x, rest.z)
		var chosen: Vector2 = flat
		var why: String = fixture.start_problem(prep.plan, rest)
		if why != "":
			chosen = fixture.nearest_start(prep.plan, flat, taken, member.length_m * 0.5)
			if chosen == Vector2.INF:
				prep.message = (
					"FIXTURE ERROR (seed %d): no start for %s fish %d, rest start (%.3f, %.3f) %s"
					% [LAYOUT_SEED, id, index, rest.x, rest.z, why]
				)
				return prep
			prep.moved += 1
		taken.append(chosen)
		var low: float = ItemRig.band_low(prep.setup, member, chosen.x, chosen.y)
		var high: float = ItemRig.band_top(prep.setup, member, chosen.x, chosen.y)
		var inset: float = (Api.tuning() as FishSwimTuning).band_inset_m
		var height: float = clampf(rest.y, low + inset, maxf(high - inset, low + inset))
		var start: Vector3 = Vector3(chosen.x, height, chosen.y)
		prep.starts.append(start)
		var placed: Object = Api.pose_of(start, float(pose.get("yaw")))
		var spec: Dictionary = specs[index]
		spec["pose"] = placed
		if Rig.add(prep.setup, spec) == null:
			prep.message = "the fish could not be added"
			return prep
	return prep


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
	var prep: Prep = prepare(id, with_items)
	if not prep.ok():
		return {"ok": false, "fixture": prep.message}
	var setup: Rig.Setup = prep.setup
	var layout: Layout = prep.layout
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
	var grown: ItemRig.Grown = ItemRig.Grown.new(count)
	var gate_ratio: float = ItemApi.tuning_number(Api.tuning(), "item_gate_ratio")
	var blocked: Dictionary = {}
	for index: int in total_steps:
		just_changed = false
		if with_items and index > 0 and index % change_steps == 0:
			k += 1
			layout.fish = obs.position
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
			var fresh: Array[String] = []
			if just_changed:
				fresh = layout.changed
			var near: Dictionary = grown.read(
				fish,
				at,
				layout.boxes,
				fresh,
				ItemRig.radius_h(setup.members[fish]) * gate_ratio,
				time,
				setup.members[fish].length_m
			)
			overs.read(
				fish,
				at,
				obs.recovering[fish] != 0,
				layout.boxes,
				blocked,
				just_changed or index == 0,
				time,
				near
			)
			for box: ItemRig.Box in layout.boxes:
				var over: bool = box.plan_inside(at.x, at.z)
				if just_changed and over and at.y < box.top + wanted and box.uid in layout.changed:
					spared[box.uid] = time + ItemRig.EASE_LIMIT_S
				if near.has(box.uid):
					continue
				if not spared.has(box.uid):
					continue
				if not over or at.y >= box.top + wanted or time > float(spared[box.uid]):
					spared.erase(box.uid)
			if obs.recovering[fish] == 0:
				for box: ItemRig.Box in layout.boxes:
					if spared.has(box.uid) or near.has(box.uid):
						continue
					if box.inside(at):
						hit = true
						break
			if obs.recovering[fish] == 0:
				for box: ItemRig.Box in layout.boxes:
					if spared.has(box.uid) or near.has(box.uid):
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
		"rejected": layout.rejected,
		"reasons": layout.reasons,
		"moved_starts": prep.moved,
		"starts": prep.starts,
		"rest_starts": prep.rest,
		"longest_inside": longest,
		"clipped": clipped,
		"worst_margin": worst_margin,
		"idle_share": idle_share,
		"cruise_fraction": cruise_fraction,
		"smooth": smooth,
		"limits": limits,
		"vertical": vertical,
		"over": overs,
		"grown": grown,
	}
	result["wall_ms"] = Time.get_ticks_msec() - started
	print(
		(
			"FishItemRuns %s %d s at 1/%d s: %d ms, %d change candidates rejected %s, %d starts moved"
			% [
				id,
				roundi(seconds),
				roundi(1.0 / step),
				result["wall_ms"],
				layout.rejected,
				layout.reasons,
				prep.moved
			]
		)
	)
	return result


## The static run of the catalog-wide cases (ADR 0016 Amendment 5): the seed 4242 layout of
## `prepare` (per-species free space, connected-start preconditions and start choice, all
## unchanged), `count` fish of `id`, no change script, `seconds` simulated in all, the settling
## time included. Light checker set: the #35 smoothness caps and the longest continuous time per
## fish with the centre inside an item box while not in the recovery ease, at every step including
## the settling. With no change script there is no changed item, so the exemption of `_run` (it
## only ever spares a box changed in the step) is empty; the inside check still skips the recovery
## ease, as in `_run`. Cached under its own key.
static func static_run(id: StringName, seconds: float, step: float, count: int) -> Dictionary:
	var key: String = "static/%s/%d/%d/%d" % [id, roundi(seconds), roundi(1.0 / step), count]
	if not _cache.has(key):
		_cache[key] = _static(id, seconds, step, count)
	return _cache[key]


static func _static(id: StringName, seconds: float, step: float, count: int) -> Dictionary:
	var started: int = Time.get_ticks_msec()
	var prep: Prep = prepare(id, true, count)
	if not prep.ok():
		return {"ok": false, "fixture": prep.message}
	var setup: Rig.Setup = prep.setup
	var boxes: Array[ItemRig.Box] = prep.layout.boxes
	var fish_count: int = setup.members.size()
	var obs: Rig.Observer = Rig.Observer.new(setup)
	var smooth: Rig.Smooth = Rig.Smooth.new(setup.members)
	var run_s: PackedFloat64Array = PackedFloat64Array()
	var longest: PackedFloat64Array = PackedFloat64Array()
	run_s.resize(fish_count)
	longest.resize(fish_count)
	for index: int in roundi(seconds / step):
		setup.sim.call("step", step)
		obs.read()
		smooth.check(obs, (index + 1) * step, step)
		for fish: int in fish_count:
			var hit: bool = false
			if obs.recovering[fish] == 0:
				var at: Vector3 = obs.position[fish]
				for box: ItemRig.Box in boxes:
					if box.inside(at):
						hit = true
						break
			if hit:
				run_s[fish] += step
				longest[fish] = maxf(longest[fish], run_s[fish])
			else:
				run_s[fish] = 0.0
	var wall_ms: int = Time.get_ticks_msec() - started
	print(
		(
			"FishItemRuns static %s %d fish %d s at 1/%d s: %d ms, %d starts moved"
			% [id, fish_count, roundi(seconds), roundi(1.0 / step), wall_ms, prep.moved]
		)
	)
	return {
		"ok": true,
		"id": id,
		"count": fish_count,
		"items": prep.layout.model.get_item_count(),
		"longest_inside": longest,
		"smooth": smooth,
		"wall_ms": wall_ms,
	}
