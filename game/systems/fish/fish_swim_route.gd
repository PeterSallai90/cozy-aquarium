class_name FishSwimRoute
extends RefCounted
## The route planner of ADR 0016 Amendment 4, pure and static: a way round the placed items in the
## plan view for a fish whose goal is out of sight. A* over the convex corners of the free space
## (the footprints of the items the fish may not pass over, grown by the gated radius plus
## item_route_margin_ratio, and the places those grown edges meet each other and the soft glass),
## with the same clear-leg test as the line of sight. Draws no random number.

## Corners closer than this (metres) are one vertex.
const _MERGE_M: float = 1.0e-6
## A vertex lies outside a grown footprint when it is at least this far from being inside (metres).
const _EDGE_EPS_M: float = 1.0e-6


## Plans a route from `from` to `to` (plan positions) round the items `mask` marks 0. On success
## `out` holds the waypoints without `from` and with `to` last (just `to` when the goal is in
## sight). False when there is no route within item_route_max_nodes expansions, or the route is
## longer than item_route_max_ratio times the straight distance. `out` is left empty on failure.
static func plan(
	world: FishSwimWorld,
	params: FishSwimParams,
	tuning: FishSwimTuning,
	mask: PackedByteArray,
	from: Vector2,
	to: Vector2,
	out: PackedVector2Array
) -> bool:
	out.clear()
	var obstacles: FishSwimObstacles = world.obstacles
	var gate: float = params.item_radius_m * tuning.item_gate_ratio
	var tolerance: float = params.item_radius_m * tuning.item_escape_depth_ratio
	if _clear(obstacles, from, to, gate, tolerance, mask, true):
		out.append(to)
		return true
	var straight: float = from.distance_to(to)
	var vertices: PackedVector2Array = _vertices(world, params, tuning, mask, from, to)
	# Nodes: 0 is the start, 1 the goal, then the vertices.
	var points: PackedVector2Array = PackedVector2Array([from, to])
	points.append_array(vertices)
	var count: int = points.size()
	var cost: PackedFloat64Array = PackedFloat64Array()
	cost.resize(count)
	cost.fill(INF)
	var parent: PackedInt32Array = PackedInt32Array()
	parent.resize(count)
	parent.fill(-1)
	var closed: PackedByteArray = PackedByteArray()
	closed.resize(count)
	cost[0] = 0.0
	var expansions: int = 0
	var found: bool = false
	while true:
		var best: int = -1
		var best_score: float = INF
		for node: int in count:
			if closed[node] == 1 or cost[node] == INF:
				continue
			var score: float = cost[node] + points[node].distance_to(to)
			# Strict: on equal scores the lower index (the order of the sorted vertices) wins.
			if score < best_score - 1.0e-12:
				best = node
				best_score = score
		if best < 0:
			break
		if best == 1:
			found = true
			break
		if expansions >= tuning.item_route_max_nodes:
			break
		expansions += 1
		closed[best] = 1
		for other: int in count:
			if other == best or closed[other] == 1 or other == 0:
				continue
			var step: float = cost[best] + points[best].distance_to(points[other])
			if step >= cost[other] - 1.0e-12:
				continue
			var ends: bool = best < 2 or other < 2
			if _clear(obstacles, points[best], points[other], gate, tolerance, mask, ends):
				cost[other] = step
				parent[other] = best
	if not found or cost[1] > tuning.item_route_max_ratio * straight:
		return false
	var reverse: PackedVector2Array = PackedVector2Array()
	var node: int = 1
	while node > 0:
		reverse.append(points[node])
		node = parent[node]
	for k: int in range(reverse.size() - 1, -1, -1):
		out.append(reverse[k])
	return true


## True when a leg of the route from `from` runs through the open part of a gap between two items
## (wider than twice the gated radius). The gap steering centres a fish in such a gap (ADR 0016
## Amendment 1), and it is tested for a fish that heads at the gap; a corner-to-corner leg runs a
## few millimetres from one face of a gap only just wide enough, so a fish does not follow the
## route there.
static func threads_gap(
	world: FishSwimWorld,
	params: FishSwimParams,
	tuning: FishSwimTuning,
	mask: PackedByteArray,
	from: Vector2,
	route: PackedVector2Array
) -> bool:
	var obstacles: FishSwimObstacles = world.obstacles
	var gate: float = params.item_radius_m * tuning.item_gate_ratio
	var a: Vector2 = from
	for b: Vector2 in route:
		for first: int in obstacles.size():
			if mask[first] == 1:
				continue
			for second: int in range(first + 1, obstacles.size()):
				if mask[second] == 0 and _crosses_gap(obstacles, first, second, a, b, gate):
					return true
		a = b
	return false


static func _crosses_gap(
	obstacles: FishSwimObstacles, first: int, second: int, a: Vector2, b: Vector2, gate: float
) -> bool:
	var one: FishSwimObstacle = obstacles.get_at(first)
	var two: FishSwimObstacle = obstacles.get_at(second)
	var near_a: Vector2 = one.closest_point(two.centre)
	var near_b: Vector2 = two.closest_point(near_a)
	near_a = one.closest_point(near_b)
	if near_a.distance_to(near_b) <= 2.0 * gate + _EDGE_EPS_M:
		return false
	return Geometry2D.segment_intersects_segment(a, b, near_a, near_b) != null


## True when the straight leg crosses no grown footprint of an item the fish may not pass over. A
## leg that ends at the start or the goal (`ends`) is also tried backwards: an end deeper than the
## tolerance inside a grown footprint (an escaping fish, an override goal near an item) only counts
## the box itself, as for the start in the line of sight.
static func _clear(
	obstacles: FishSwimObstacles,
	a: Vector2,
	b: Vector2,
	gate: float,
	tolerance: float,
	mask: PackedByteArray,
	ends: bool
) -> bool:
	var from: Vector3 = Vector3(a.x, 0.0, a.y)
	var to: Vector3 = Vector3(b.x, 0.0, b.y)
	if not obstacles.segment_blocked(from, to, gate, tolerance, mask):
		return true
	return ends and not obstacles.segment_blocked(to, from, gate, tolerance, mask)


## The vertices: corners of the grown footprints of the near items that are outside every grown
## footprint and inside the soft glass limits, with the places the grown edges meet each other and
## the glass. Sorted by position, so the order of the items does not matter.
static func _vertices(
	world: FishSwimWorld,
	params: FishSwimParams,
	tuning: FishSwimTuning,
	mask: PackedByteArray,
	from: Vector2,
	to: Vector2
) -> PackedVector2Array:
	var obstacles: FishSwimObstacles = world.obstacles
	var grow: float = (
		params.item_radius_m * tuning.item_gate_ratio * (1.0 + tuning.item_route_margin_ratio)
	)
	var hard: Vector2 = _soft_limits(world, params, tuning)
	var near: PackedInt32Array = PackedInt32Array()
	var middle: Vector2 = (from + to) * 0.5
	var reach: float = from.distance_to(to) * 0.5 + tuning.recovery_search_m + grow
	for index: int in obstacles.near(middle, reach):
		if index >= mask.size() or mask[index] == 0:
			near.append(index)
	var edges: Array[Array] = FishSwimFree.edge_list(obstacles, near, grow)
	var rim: Array[Array] = FishSwimFree.rim_list(hard)
	var raw: Array[Vector2] = []
	for edge: Array in edges:
		raw.append(edge[0])
	raw.append_array(FishSwimFree.edge_crossings(edges, rim))
	var kept: Array[Vector2] = []
	for point: Vector2 in raw:
		if absf(point.x) > hard.x + _EDGE_EPS_M or absf(point.y) > hard.y + _EDGE_EPS_M:
			continue
		var inside: bool = false
		for index: int in near:
			if obstacles.get_at(index).inside_grown(point, grow - _EDGE_EPS_M):
				inside = true
				break
		if not inside:
			kept.append(point)
	kept.sort_custom(_before)
	var result: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in kept:
		if result.is_empty() or result[result.size() - 1].distance_to(point) > _MERGE_M:
			result.append(point)
	return result


static func _before(a: Vector2, b: Vector2) -> bool:
	if absf(a.x - b.x) > _MERGE_M:
		return a.x < b.x
	return a.y < b.y


## The soft glass limits of the centre of a fish (x and z), the ones FishSwimFree uses.
static func _soft_limits(
	world: FishSwimWorld, params: FishSwimParams, tuning: FishSwimTuning
) -> Vector2:
	var radius: float = params.extents.horizontal_radius_m
	return Vector2(
		maxf(
			FishSwimLimits.half_extent(world.interior_size_m.x, radius) - tuning.wall_margin_m, 0.0
		),
		maxf(
			FishSwimLimits.half_extent(world.interior_size_m.z, radius) - tuning.wall_margin_m, 0.0
		)
	)
