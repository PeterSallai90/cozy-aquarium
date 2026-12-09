class_name FishSwimObstacles
extends RefCounted
## The placed items of one tank as the steering model sees them (ADR 0016 rule 1): a list of
## FishSwimObstacle, never null in a world (empty by default), plus the queries the steering and
## the recovery target search need. Pure, no Node; the set is rebuilt from the model on every
## item change and replaced as a whole.

## The shape centre of each item (see shape_centre), per touch distance.
var _list: Array[FishSwimObstacle] = []
var _centres: Dictionary[float, PackedVector2Array] = {}


static func create(list: Array[FishSwimObstacle]) -> FishSwimObstacles:
	var made: FishSwimObstacles = FishSwimObstacles.new()
	made._list = list.duplicate()
	return made


## The set of `items` standing on the bed (`surface_at(x, z)` gives its height at the origin of an
## item). Items that are not usable (PlacementRules.is_usable) are skipped.
static func from_items(
	items: Array[PlacedItem], catalog: ItemCatalog, surface_at: Callable
) -> FishSwimObstacles:
	var list: Array[FishSwimObstacle] = []
	if catalog == null:
		return create(list)
	for item: PlacedItem in items:
		var definition: ItemDefinition = catalog.get_definition(item.catalog_id)
		var surface: float = 0.0
		if surface_at.is_valid():
			surface = float(surface_at.call(item.position.x, item.position.z))
		var made: FishSwimObstacle = FishSwimObstacle.from_item(item, definition, surface)
		if made != null:
			list.append(made)
	return create(list)


func size() -> int:
	return _list.size()


func get_at(index: int) -> FishSwimObstacle:
	return _list[index]


func is_empty() -> bool:
	return _list.is_empty()


## True when both sets hold the same boxes in the same order (a recolour changes no shape).
func same_shape(other: FishSwimObstacles) -> bool:
	if other == null or other._list.size() != _list.size():
		return false
	for index: int in _list.size():
		if not _list[index].same_shape(other._list[index]):
			return false
	return true


## The indices of the boxes that contain the point.
func containing(point: Vector3) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	for index: int in _list.size():
		if _list[index].contains(point):
			result.append(index)
	return result


## The indices of the boxes whose footprint holds the point and whose top is less than `clear_m`
## below it: the point is in a box or only skims over it (the fish clips the item).
func clipped(point: Vector3, clear_m: float) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	var plan: Vector2 = Vector2(point.x, point.z)
	for index: int in _list.size():
		var item: FishSwimObstacle = _list[index]
		if point.y < item.top_m + clear_m and item.inside_grown(plan, -item.EDGE_EPSILON):
			result.append(index)
	return result


## The first item whose box, grown by `radius` horizontally and `radius_v` upwards, holds the point
## (the point is not free of it); -1 when the point is free.
func blocking(point: Vector3, radius: float, radius_v: float) -> int:
	var plan: Vector2 = Vector2(point.x, point.z)
	for index: int in _list.size():
		var item: FishSwimObstacle = _list[index]
		if point.y < item.top_m + radius_v and item.inside_grown(plan, radius):
			return index
	return -1


## The number of boxes the straight segment enters, not counting the indices in `skip`.
func crossings(from: Vector3, to: Vector3, skip: PackedInt32Array) -> int:
	var count: int = 0
	for index: int in _list.size():
		if skip.has(index):
			continue
		if _enters(_list[index], from, to, 0.0, _list[index].top_m):
			count += 1
	return count


## True when the segment runs through the footprint of an item grown by `radius`, at any height: an
## item the fish cannot pass over (not flagged in `passable`) is gone round, never over (ADR 0016
## Amendment 3). A start deeper than `tolerance` inside a grown footprint only counts the
## box itself (the fish is on its way out of that zone). Items flagged 1 in `passable` (the fish
## swims over them) never block.
func segment_blocked(
	from: Vector3, to: Vector3, radius: float, tolerance: float, passable: PackedByteArray
) -> bool:
	var plan: Vector2 = Vector2(from.x, from.z)
	for index: int in _list.size():
		if passable[index] == 1:
			continue
		var item: FishSwimObstacle = _list[index]
		if item.grown_depth(plan, radius) > tolerance:
			if _enters(item, from, to, 0.0, INF):
				return true
		elif _enters(item, from, to, radius, INF):
			return true
	return false


## The boxes of this set whose footprint is within `reach` of the plan point.
func near(point: Vector2, reach: float) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	for index: int in _list.size():
		if _list[index].plan_distance(point) <= reach:
			result.append(index)
	return result


func _enters(
	item: FishSwimObstacle, from: Vector3, to: Vector3, radius: float, below: float
) -> bool:
	var along: Vector2 = Vector2(to.x - from.x, to.z - from.z)
	var length: float = along.length()
	if length < 1.0e-9:
		var point: Vector2 = Vector2(from.x, from.z)
		return item.inside_grown(point, radius) and minf(from.y, to.y) < below
	var span: Vector2 = item.line_span(Vector2(from.x, from.z), along / length, radius)
	if span.x == INF:
		return false
	var enter: float = maxf(span.x, 0.0) / length
	var leave: float = minf(span.y / length, 1.0)
	if leave - enter <= 1.0e-9:
		return false
	var y_in: float = lerpf(from.y, to.y, enter)
	var y_out: float = lerpf(from.y, to.y, leave)
	return minf(y_in, y_out) < below


## The plan centre of the shape the item belongs to: items closer than `touch_m` (touching rocks,
## or rocks a fish cannot pass between) are one shape. Cached per `touch_m`.
func shape_centre(index: int, touch_m: float) -> Vector2:
	if not _centres.has(touch_m):
		_centres[touch_m] = _build_centres(touch_m)
	return (_centres[touch_m] as PackedVector2Array)[index]


func _build_centres(touch_m: float) -> PackedVector2Array:
	var count: int = _list.size()
	var root: PackedInt32Array = PackedInt32Array()
	root.resize(count)
	for index: int in count:
		root[index] = index
	for first: int in count:
		for second: int in range(first + 1, count):
			if _touch(_list[first], _list[second], touch_m):
				var a: int = _root_of(root, first)
				var b: int = _root_of(root, second)
				root[maxi(a, b)] = mini(a, b)
	var low: PackedVector2Array = PackedVector2Array()
	var high: PackedVector2Array = PackedVector2Array()
	low.resize(count)
	high.resize(count)
	low.fill(Vector2(INF, INF))
	high.fill(Vector2(-INF, -INF))
	for index: int in count:
		var at_root: int = _root_of(root, index)
		var item: FishSwimObstacle = _list[index]
		for corner: Vector2 in [
			Vector2(-item.half_size.x, -item.half_size.y),
			Vector2(item.half_size.x, -item.half_size.y),
			Vector2(item.half_size.x, item.half_size.y),
			Vector2(-item.half_size.x, item.half_size.y),
		]:
			var at: Vector2 = item.to_plan(corner)
			low[at_root] = Vector2(minf(low[at_root].x, at.x), minf(low[at_root].y, at.y))
			high[at_root] = Vector2(maxf(high[at_root].x, at.x), maxf(high[at_root].y, at.y))
	var centres: PackedVector2Array = PackedVector2Array()
	centres.resize(count)
	for index: int in count:
		var at_root: int = _root_of(root, index)
		centres[index] = (low[at_root] + high[at_root]) / 2.0
	return centres


func _root_of(root: PackedInt32Array, index: int) -> int:
	var at: int = index
	while root[at] != at:
		at = root[at]
	return at


## True when two footprints touch or overlap (separating axis test with a small margin).
func _touch(a: FishSwimObstacle, b: FishSwimObstacle, touch_m: float) -> bool:
	for owner: FishSwimObstacle in [a, b]:
		var other: FishSwimObstacle = b if owner == a else a
		for axis: int in 2:
			var local: Vector2 = Vector2(1.0, 0.0) if axis == 0 else Vector2(0.0, 1.0)
			var direction: Vector2 = owner.turn(local)
			var centre_gap: float = absf((other.centre - owner.centre).dot(direction))
			var reach: float = (
				owner.half_size[axis]
				+ absf(other.turn(Vector2(other.half_size.x, 0.0)).dot(direction))
				+ absf(other.turn(Vector2(0.0, other.half_size.y)).dot(direction))
			)
			if centre_gap > reach + touch_m:
				return false
	return true
