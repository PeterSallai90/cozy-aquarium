extends RefCounted
## The fixture rules of the 10-item runs of #168 (BA decisions on the criterion "Fixture
## preconditions of the 10-item run"): the free space of one species in the plan view, judged from
## the model, its main connected area, and the checks that keep every step of the run inside the
## cases #168 promises (a fish with a way round), never in #171 (sealed pocket, fewest-items
## fallback).
##
## Connectivity is a flood fill (not FishSwimRoute.plan): the fill is independent of production,
## has no node or length limits (a route that is too long or needs too many expansions is a planner
## limit, not a sealed tank), and labels every cell, so "main area", "cut off" and "50 percent of
## the free space" are exact counts. A cell is free when it lies inside the soft glass limits of the
## fish centre and is at least the GATED avoidance radius (item_gate_ratio x radius, the width the
## steering needs) from every item footprint the species may not pass over (the production mask).
## Cells are 1 cm, 4-connected. Test helper only.

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")

const CELL_M: float = 0.01
const MIN_MAIN_SHARE: float = 0.5
## A change that drops an item on a fish needs a clear escape path at most this long (#171).
const ESCAPE_M: float = 1.0
const ESCAPE_STRIDE: int = 2


## The free space of one item set.
class Plan:
	extends RefCounted
	var free: PackedByteArray = PackedByteArray()
	## Component number per cell (1 based), 0 for a cell that is not free.
	var label: PackedInt32Array = PackedInt32Array()
	var sizes: PackedInt32Array = PackedInt32Array()
	## The label of the largest component, 0 when nothing is free.
	var main: int = 0
	var free_count: int = 0
	var boxes: Array[ItemRig.Box] = []
	var blocked: Dictionary = {}

	func main_size() -> int:
		return 0 if main == 0 else sizes[main]

	func main_share() -> float:
		return 0.0 if free_count == 0 else float(main_size()) / float(free_count)


var setup: Rig.Setup = null
var member: Rig.Member = null
var catalog: ItemCatalog = null
var tuning: FishSwimTuning = null
## The avoidance radius of the species and the radius the free space is judged with.
var radius: float = 0.0
var grow: float = 0.0
var limit: Vector2 = Vector2.ZERO
var columns: int = 0
var rows: int = 0
var origin: Vector2 = Vector2.ZERO


func _init(for_setup: Rig.Setup, for_member: Rig.Member, for_catalog: ItemCatalog) -> void:
	setup = for_setup
	member = for_member
	catalog = for_catalog
	tuning = Api.tuning() as FishSwimTuning
	radius = ItemRig.radius_h(member)
	grow = radius * tuning.item_gate_ratio
	var body: float = (member.params as FishSwimParams).extents.horizontal_radius_m
	limit = Vector2(
		maxf(FishSwimLimits.half_extent(setup.interior.x, body) - tuning.wall_margin_m, 0.0),
		maxf(FishSwimLimits.half_extent(setup.interior.z, body) - tuning.wall_margin_m, 0.0)
	)
	columns = ceili(setup.interior.x / CELL_M)
	rows = ceili(setup.interior.z / CELL_M)
	origin = Vector2(-setup.interior.x / 2.0, -setup.interior.z / 2.0)


func centre_of(cell: int) -> Vector2:
	return (
		origin
		+ Vector2((cell % columns) + 0.5, floori(float(cell) / float(columns)) + 0.5) * CELL_M
	)


## The cell of a plan point, -1 outside the tank.
func cell_of(at: Vector2) -> int:
	var column: int = floori((at.x - origin.x) / CELL_M)
	var row: int = floori((at.y - origin.y) / CELL_M)
	if column < 0 or column >= columns or row < 0 or row >= rows:
		return -1
	return row * columns + column


## The uids of the items of `items` the species may not pass over (the production mask).
func blocked_of(items: Array[PlacedItem]) -> Dictionary:
	var result: Dictionary = {}
	var world: FishSwimWorld = (
		Api.make_world(setup.interior, setup.water_line, setup.surface, setup.allowance)
		as FishSwimWorld
	)
	var made: Object = ItemApi.from_items(items, catalog, setup.surface)
	if world == null or made == null:
		return result
	world.obstacles = made as FishSwimObstacles
	var mask: PackedByteArray = FishSwimItems.new(tuning).passable_mask(
		world, member.params as FishSwimParams
	)
	for index: int in mini(mask.size(), world.obstacles.size()):
		if mask[index] == 0:
			result[world.obstacles.get_at(index).uid] = true
	return result


## The free space of the item set `items`.
func plan(items: Array[PlacedItem]) -> Plan:
	var result: Plan = Plan.new()
	result.boxes = ItemRig.item_boxes(items, setup.surface)
	result.blocked = blocked_of(items)
	var count: int = columns * rows
	result.free.resize(count)
	result.label.resize(count)
	for cell: int in count:
		var at: Vector2 = centre_of(cell)
		if absf(at.x) <= limit.x and absf(at.y) <= limit.y:
			result.free[cell] = 1
	for box: ItemRig.Box in result.boxes:
		if not result.blocked.has(box.uid):
			continue
		var reach: float = box.half.length() + grow
		var first: Vector2i = Vector2i(
			maxi(floori((box.centre.x - reach - origin.x) / CELL_M), 0),
			maxi(floori((box.centre.y - reach - origin.y) / CELL_M), 0)
		)
		var last: Vector2i = Vector2i(
			mini(ceili((box.centre.x + reach - origin.x) / CELL_M), columns - 1),
			mini(ceili((box.centre.y + reach - origin.y) / CELL_M), rows - 1)
		)
		for row: int in range(first.y, last.y + 1):
			for column: int in range(first.x, last.x + 1):
				var cell: int = row * columns + column
				if result.free[cell] == 1:
					var at: Vector2 = centre_of(cell)
					if box.plan_distance(at.x, at.y) < grow:
						result.free[cell] = 0
	_label(result)
	return result


func _label(result: Plan) -> void:
	result.sizes = PackedInt32Array([0])
	var count: int = columns * rows
	for start: int in count:
		if result.free[start] == 0 or result.label[start] != 0:
			continue
		var number: int = result.sizes.size()
		var size: int = 0
		var stack: PackedInt32Array = PackedInt32Array([start])
		result.label[start] = number
		while not stack.is_empty():
			var cell: int = stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			size += 1
			var column: int = cell % columns
			var row: int = floori(float(cell) / float(columns))
			var next: PackedInt32Array = PackedInt32Array()
			if column > 0:
				next.append(cell - 1)
			if column < columns - 1:
				next.append(cell + 1)
			if row > 0:
				next.append(cell - columns)
			if row < rows - 1:
				next.append(cell + columns)
			for other: int in next:
				if result.free[other] == 1 and result.label[other] == 0:
					result.label[other] = number
					stack.append(other)
		result.sizes.append(size)
		result.free_count += size
		if result.main == 0 or size > result.sizes[result.main]:
			result.main = number


## "" when the plan meets the 50 percent rule, else the reason.
func share_problem(result: Plan) -> String:
	if result.main_share() >= MIN_MAIN_SHARE:
		return ""
	return (
		"the main area is %.0f percent of the free space of %s (%d of %d cells), below %.0f"
		% [
			result.main_share() * 100.0,
			member.species_id,
			result.main_size(),
			result.free_count,
			MIN_MAIN_SHARE * 100.0
		]
	)


## "" when the start `at` of a fish lies in the main area, at least the avoidance radius from every
## item (footprint) and from the glass, else the reason.
func start_problem(result: Plan, at: Vector3) -> String:
	var flat: Vector2 = Vector2(at.x, at.z)
	var cell: int = cell_of(flat)
	if cell < 0 or result.label[cell] != result.main:
		return (
			"not in the main connected area (%s)"
			% ("outside" if cell < 0 else _where(result, cell))
		)
	for box: ItemRig.Box in result.boxes:
		var gap: float = box.plan_distance(at.x, at.z)
		if gap < radius:
			return (
				"%.3f m from item %s, closer than the avoidance radius %.3f m"
				% [gap, box.uid, radius]
			)
	var glass: float = minf(
		setup.interior.x / 2.0 - absf(at.x), setup.interior.z / 2.0 - absf(at.z)
	)
	if glass < radius:
		return "%.3f m from the glass, closer than the avoidance radius %.3f m" % [glass, radius]
	return ""


func _where(result: Plan, cell: int) -> String:
	if result.label[cell] == 0:
		return "inside an item or its avoidance zone"
	return "a sealed pocket or side area of %d cells" % result.sizes[result.label[cell]]


## The main-area cell nearest to `want` that also meets the start rule and is at least `spacing`
## from every point of `taken`; Vector2.INF when none.
func nearest_start(result: Plan, want: Vector2, taken: Array[Vector2], spacing: float) -> Vector2:
	var best: Vector2 = Vector2.INF
	var best_gap: float = INF
	for cell: int in columns * rows:
		if result.label[cell] != result.main:
			continue
		var at: Vector2 = centre_of(cell)
		var gap: float = at.distance_to(want)
		if gap >= best_gap:
			continue
		if start_problem(result, Vector3(at.x, 0.0, at.y)) != "":
			continue
		var crowded: bool = false
		for other: Vector2 in taken:
			if other.distance_to(at) < spacing:
				crowded = true
				break
		if not crowded:
			best = at
			best_gap = gap
	return best


## "" when the step from `before` to `after` keeps the precondition, else the reason:
## (1) no free cell of the main area of `before` is cut off (a cell the changed item covers is not
## free any more, so it is exempt by itself), the cells that stay free lie in the one largest
## component and it holds 50 percent of the free space; (2) no fish that the new or moved item
## reaches (inside its grown footprint) is left without a clear escape path within 1.0 m.
func accept(before: Plan, after: Plan, changed: Array[String], fish: PackedVector3Array) -> String:
	if after.main == 0:
		return "nothing is free any more"
	var seen: Dictionary = {}
	for cell: int in columns * rows:
		if before.label[cell] == before.main and after.free[cell] == 1:
			seen[after.label[cell]] = true
	if seen.size() > 1:
		return "cuts %d parts of the main area apart" % seen.size()
	if seen.size() == 1 and not seen.has(after.main):
		return "the main area is no longer the largest"
	var thin: String = share_problem(after)
	if thin != "":
		return thin
	for index: int in fish.size():
		var at: Vector3 = fish[index]
		for box: ItemRig.Box in after.boxes:
			if (
				box.uid in changed
				and after.blocked.has(box.uid)
				and box.plan_distance(at.x, at.z) < radius
				and not _escapes(after, Vector2(at.x, at.z))
			):
				return "drops %s on fish %d with no clear escape within 1 m" % [box.uid, index]
	return ""


func _escapes(after: Plan, from: Vector2) -> bool:
	var targets: Array[Vector2] = []
	for cell: int in range(0, columns * rows):
		if after.label[cell] == after.main:
			var at: Vector2 = centre_of(cell)
			if at.distance_to(from) <= ESCAPE_M and (cell % columns) % ESCAPE_STRIDE == 0:
				targets.append(at)
	targets.sort_custom(
		func(a: Vector2, b: Vector2) -> bool: return a.distance_to(from) < b.distance_to(from)
	)
	for target: Vector2 in targets:
		if _leg_clear(after, from, target):
			return true
	return false


## The straight leg crosses no footprint of an item the species may not pass over, except the ones
## that contain its start (the fish leaves the item that fell on it).
func _leg_clear(after: Plan, from: Vector2, to: Vector2) -> bool:
	var steps: int = maxi(ceili(from.distance_to(to) / CELL_M), 1)
	for box: ItemRig.Box in after.boxes:
		if not after.blocked.has(box.uid) or box.plan_inside(from.x, from.y):
			continue
		for step: int in range(1, steps + 1):
			var at: Vector2 = from.lerp(to, float(step) / float(steps))
			if box.plan_inside(at.x, at.y):
				return false
	return true
