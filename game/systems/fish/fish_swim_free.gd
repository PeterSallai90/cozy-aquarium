class_name FishSwimFree
extends RefCounted
## The item-aware part of the one recovery target search (ADR 0016 rule 5), static and pure: the
## nearest point that is free of every placed item and whose straight path from the start crosses
## no item except the ones that contain the start. FishSwimLimits.nearest_valid calls it when the
## world has items.
##
## A finite candidate set is enough: the nearest free point of a union of rectangles lies on the
## boundary of the free space, so the candidates are the projections of the start onto the edges of
## the footprints grown by a radius, the corners and the intersections of these edges with each
## other and with the glass limits, plus the point above a passable item. Two tiers: the clearance
## tier (grown by the avoidance radius, the fish can swim away at once) and the tight tier (grown by
## a hair, when no clearance point has a clear path). Within a tier the nearest candidate with a
## clear path wins.


## The nearest free point (see above), `base` (the plain clamp) when there is none. `clear` asks
## for the clearance tier only and for a start that is already free of the grown footprints.
static func nearest(
	world: FishSwimWorld,
	params: FishSwimParams,
	tuning: FishSwimTuning,
	at: Vector3,
	base: Vector3,
	scratch: FishSwimLimits.Vertical,
	clear: bool,
	prefer: Vector3
) -> Vector3:
	var obstacles: FishSwimObstacles = world.obstacles
	var radius: float = params.item_radius_m * tuning.item_gate_ratio
	var radius_v: float = params.item_radius_v_m
	if (
		obstacles.clipped(base, 0.0).is_empty()
		and (not clear or obstacles.blocking(base, radius, radius_v) < 0)
	):
		return base
	var search: float = tuning.recovery_search_m
	var near: PackedInt32Array = obstacles.near(Vector2(at.x, at.z), search + radius)
	var skip: PackedInt32Array = obstacles.clipped(at, 0.0)
	var hard: Vector2 = Vector2(
		maxf(
			(
				FishSwimLimits.half_extent(
					world.interior_size_m.x, params.extents.horizontal_radius_m
				)
				- tuning.wall_margin_m
			),
			0.0
		),
		maxf(
			(
				FishSwimLimits.half_extent(
					world.interior_size_m.z, params.extents.horizontal_radius_m
				)
				- tuning.wall_margin_m
			),
			0.0
		)
	)
	var tiers: Array[Vector2] = [Vector2(radius, radius_v)]
	if not clear:
		tiers.append(Vector2(tuning.item_tight_margin_m, tuning.item_tight_margin_m))
	var found: Array[Array] = []
	for tier: int in tiers.size():
		var grow: Vector2 = tiers[tier]
		var points: Array[Vector3] = _candidates(
			obstacles, near, grow, hard, at, world, params, tuning, scratch
		)
		for point: Vector3 in points:
			if point.distance_to(at) > search or not obstacles.containing(point).is_empty():
				continue
			if tier == 0 and obstacles.blocking(point, radius, radius_v) >= 0:
				continue
			var near_key: float = snappedf(point.distance_to(at), tuning.item_tight_margin_m)
			var side: float = 0.0 if not prefer.is_finite() else point.distance_to(prefer)
			found.append([tier, near_key, point, side])
	found.sort_custom(_before)
	for entry: Array in found:
		if obstacles.crossings(at, entry[2], skip) == 0:
			return entry[2]
	return base


static func _before(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] < b[0]
	if a[1] != b[1]:
		return a[1] < b[1]
	return a[3] < b[3]


## The candidate points of one tier, clamped to the glass limits and the band.
static func _candidates(
	obstacles: FishSwimObstacles,
	near: PackedInt32Array,
	grow: Vector2,
	hard: Vector2,
	at: Vector3,
	world: FishSwimWorld,
	params: FishSwimParams,
	tuning: FishSwimTuning,
	scratch: FishSwimLimits.Vertical
) -> Array[Vector3]:
	var start: Vector2 = Vector2(at.x, at.z)
	var edges: Array[Array] = edge_list(obstacles, near, grow.x)
	var rim: Array[Array] = rim_list(hard)
	var plan: Array[Vector2] = []
	for edge: Array in edges:
		plan.append(_closest(start, edge[0], edge[1]))
		plan.append(edge[0])
	plan.append_array(edge_crossings(edges, rim))
	var result: Array[Vector3] = []
	for point: Vector2 in plan:
		result.append(
			FishSwimLimits.clamp_to_limits(
				world,
				params,
				Vector3(point.x, at.y, point.y),
				tuning.wall_margin_m,
				tuning.band_inset_m,
				scratch
			)
		)
	for index: int in near:
		var lifted: float = obstacles.get_at(index).top_m + grow.y
		var up: Vector3 = FishSwimLimits.clamp_to_limits(
			world,
			params,
			Vector3(at.x, lifted, at.z),
			tuning.wall_margin_m,
			tuning.band_inset_m,
			scratch
		)
		if up.y >= lifted - 1.0e-6:
			result.append(up)
	return result


## The edges ([from, to, owner]) of the footprints of the items `near`, each grown by `grow` metres
## on every side (square corners); the first point of an edge is its corner.
static func edge_list(
	obstacles: FishSwimObstacles, near: PackedInt32Array, grow: float
) -> Array[Array]:
	var edges: Array[Array] = []
	for index: int in near:
		var item: FishSwimObstacle = obstacles.get_at(index)
		var reach: Vector2 = item.half_size + Vector2(grow, grow)
		var corners: Array[Vector2] = [
			item.to_plan(Vector2(-reach.x, -reach.y)),
			item.to_plan(Vector2(reach.x, -reach.y)),
			item.to_plan(Vector2(reach.x, reach.y)),
			item.to_plan(Vector2(-reach.x, reach.y)),
		]
		for k: int in 4:
			edges.append([corners[k], corners[(k + 1) % 4], index])
	return edges


## The four glass lines ([from, to, -1]) of the limits `hard` (x and z).
static func rim_list(hard: Vector2) -> Array[Array]:
	var glass: Array[Vector2] = [
		Vector2(-hard.x, -hard.y),
		Vector2(hard.x, -hard.y),
		Vector2(hard.x, hard.y),
		Vector2(-hard.x, hard.y)
	]
	var rim: Array[Array] = []
	for k: int in 4:
		rim.append([glass[k], glass[(k + 1) % 4], -1])
	return rim


## The intersections of the edges of different items with each other and with the glass lines.
static func edge_crossings(edges: Array[Array], rim: Array[Array]) -> Array[Vector2]:
	var found: Array[Vector2] = []
	for first: int in edges.size():
		for second: int in range(first + 1, edges.size()):
			if edges[first][2] != edges[second][2]:
				_cross(edges[first], edges[second], found)
		for wall: Array in rim:
			_cross(edges[first], wall, found)
	return found


static func _closest(point: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var along: Vector2 = b - a
	var length_sq: float = along.length_squared()
	if length_sq < 1.0e-18:
		return a
	return a + along * clampf((point - a).dot(along) / length_sq, 0.0, 1.0)


## Appends the intersection of two edges (each [from, to, owner]) when they cross.
static func _cross(first: Array, second: Array, into: Array[Vector2]) -> void:
	var p: Vector2 = first[0]
	var r: Vector2 = (first[1] as Vector2) - p
	var q: Vector2 = second[0]
	var s: Vector2 = (second[1] as Vector2) - q
	var denominator: float = r.cross(s)
	if absf(denominator) < 1.0e-12:
		return
	var t: float = (q - p).cross(s) / denominator
	var u: float = (q - p).cross(r) / denominator
	if t >= 0.0 and t <= 1.0 and u >= 0.0 and u <= 1.0:
		into.append(p + r * t)
