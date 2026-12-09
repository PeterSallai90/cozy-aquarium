class_name FishSwimObstacle
extends RefCounted
## One placed item as the steering model sees it (ADR 0016 rule 1): plain numbers, no Node and no
## catalog reference. The box is the oriented footprint rectangle (centre x and z, half sizes along
## its own axes, rotated by `angle` with the axes of PlacementRules: u = (cos, -sin), v = (sin,
## cos)) from the bed up to `top_m`. All lengths are metres in the tank frame.

## A point on the edge of a grown footprint (a candidate of the target search) counts as outside it.
const EDGE_EPSILON: float = 1.0e-7

## Two grown footprints are apart when they are separated by more than this (metres).
const APART_TOLERANCE_M: float = 1.0e-4

var uid: String = ""
## Plan-view centre (x, z).
var centre: Vector2 = Vector2.ZERO
## Half size along the own u and v axes.
var half_size: Vector2 = Vector2.ZERO
## Rotation about +Y in radians (deg_to_rad(rotation_y)).
var angle: float = 0.0
## Height of the top of the box above the tank floor.
var top_m: float = 0.0
var _cos: float = 1.0
var _sin: float = 0.0


static func create(
	new_uid: String, new_centre: Vector2, new_half: Vector2, new_angle: float, new_top: float
) -> FishSwimObstacle:
	var made: FishSwimObstacle = FishSwimObstacle.new()
	made.uid = new_uid
	made.centre = new_centre
	made.half_size = new_half
	made.angle = new_angle
	made.top_m = new_top
	made._cos = cos(new_angle)
	made._sin = sin(new_angle)
	return made


## The obstacle of a placed item standing on a bed of height `surface_m` at its origin; null when
## the item is not usable (PlacementRules.is_usable).
static func from_item(
	item: PlacedItem, definition: ItemDefinition, surface_m: float
) -> FishSwimObstacle:
	if item == null or not PlacementRules.is_usable(definition, item):
		return null
	var size: Vector3 = definition.footprint_cm
	return create(
		item.uid,
		Vector2(item.position.x, item.position.z),
		Vector2(size.x * item.scale / 200.0, size.z * item.scale / 200.0),
		deg_to_rad(item.rotation_y),
		PlacementRules.item_top(surface_m, size, item.scale)
	)


## True when the point lies in the box (no radius added).
func contains(point: Vector3) -> bool:
	if point.y > top_m:
		return false
	var local: Vector2 = to_local(Vector2(point.x, point.z))
	return absf(local.x) <= half_size.x and absf(local.y) <= half_size.y


func same_shape(other: FishSwimObstacle) -> bool:
	return (
		other != null
		and uid == other.uid
		and centre == other.centre
		and half_size == other.half_size
		and angle == other.angle
		and top_m == other.top_m
	)


## A plan point in the own axes of the footprint (origin at the centre).
func to_local(point: Vector2) -> Vector2:
	var d: Vector2 = point - centre
	return Vector2(d.x * _cos - d.y * _sin, d.x * _sin + d.y * _cos)


## A point in the own axes in the plan.
func to_plan(local: Vector2) -> Vector2:
	return centre + turn(local)


## A direction in the own axes in the plan (rotation only).
func turn(local: Vector2) -> Vector2:
	return Vector2(local.x * _cos + local.y * _sin, -local.x * _sin + local.y * _cos)


## A plan direction in the own axes (rotation only).
func turn_back(plan: Vector2) -> Vector2:
	return Vector2(plan.x * _cos - plan.y * _sin, plan.x * _sin + plan.y * _cos)


## The point of the footprint closest to a plan point (the point itself inside).
func closest_point(point: Vector2) -> Vector2:
	var local: Vector2 = to_local(point)
	return to_plan(
		Vector2(
			clampf(local.x, -half_size.x, half_size.x), clampf(local.y, -half_size.y, half_size.y)
		)
	)


## The plan distance of a point to the footprint; 0 inside.
func plan_distance(point: Vector2) -> float:
	var local: Vector2 = to_local(point)
	var out_u: float = maxf(absf(local.x) - half_size.x, 0.0)
	var out_v: float = maxf(absf(local.y) - half_size.y, 0.0)
	return sqrt(out_u * out_u + out_v * out_v)


## True when the footprint point closest to a plan point is a corner (the point lies diagonally
## off the footprint), false when it is on a face.
func nearest_is_corner(point: Vector2) -> bool:
	var local: Vector2 = to_local(point)
	return absf(local.x) > half_size.x and absf(local.y) > half_size.y


## The unit direction away from the footprint at a plan point: from the closest point outside,
## through the nearest face inside.
func outward(point: Vector2) -> Vector2:
	var local: Vector2 = to_local(point)
	var clamped: Vector2 = Vector2(
		clampf(local.x, -half_size.x, half_size.x), clampf(local.y, -half_size.y, half_size.y)
	)
	var off: Vector2 = local - clamped
	if off.length_squared() > 1.0e-18:
		return turn(off.normalized())
	var gap_u: float = half_size.x - absf(local.x)
	var gap_v: float = half_size.y - absf(local.y)
	if gap_u < gap_v:
		return turn(Vector2(1.0 if local.x >= 0.0 else -1.0, 0.0))
	return turn(Vector2(0.0, 1.0 if local.y >= 0.0 else -1.0))


## True when the plan point lies strictly inside the footprint grown by `radius`.
func inside_grown(point: Vector2, radius: float) -> bool:
	var local: Vector2 = to_local(point)
	return (
		absf(local.x) < half_size.x + radius - EDGE_EPSILON
		and absf(local.y) < half_size.y + radius - EDGE_EPSILON
	)


## How far inside the footprint grown by `radius` a plan point is (the distance to the nearest
## face of the grown rectangle); 0 or less outside.
func grown_depth(point: Vector2, radius: float) -> float:
	var local: Vector2 = to_local(point)
	return minf(half_size.x + radius - absf(local.x), half_size.y + radius - absf(local.y))


## True when this footprint and `other`, both grown as squares by `grow` (the rect of
## `brake_distance`), do not overlap: a separating-axis test on the four axes of the two rectangles,
## apart when the gap on one of them is more than APART_TOLERANCE_M.
func grown_apart(other: FishSwimObstacle, grow: float) -> bool:
	var between: Vector2 = other.centre - centre
	var axes: Array[Vector2] = [
		turn(Vector2.RIGHT), turn(Vector2.DOWN), other.turn(Vector2.RIGHT), other.turn(Vector2.DOWN)
	]
	for axis: Vector2 in axes:
		var mine: float = (
			(half_size.x + grow) * absf(axis.dot(turn(Vector2.RIGHT)))
			+ (half_size.y + grow) * absf(axis.dot(turn(Vector2.DOWN)))
		)
		var theirs: float = (
			(other.half_size.x + grow) * absf(axis.dot(other.turn(Vector2.RIGHT)))
			+ (other.half_size.y + grow) * absf(axis.dot(other.turn(Vector2.DOWN)))
		)
		if absf(axis.dot(between)) - mine - theirs > APART_TOLERANCE_M:
			return true
	return false


## The distance in the plan, along the unit direction `dir`, until a fish at `from` meets the
## footprint grown by `radius` less `tolerance` (the stop line): INF when the ray misses, 0 for a
## fish already past the line whose heading points further in, INF when it heads out.
func brake_distance(from: Vector2, dir: Vector2, radius: float, tolerance: float) -> float:
	var local: Vector2 = to_local(from)
	var reach: Vector2 = half_size + Vector2(1.0, 1.0) * maxf(radius - tolerance, 0.0)
	var gap_u: float = reach.x - absf(local.x)
	var gap_v: float = reach.y - absf(local.y)
	if gap_u > 0.0 and gap_v > 0.0:
		# Already past the stop line: free to leave, held when the heading points further in.
		var rate: float = 0.0
		if gap_u < gap_v:
			rate = turn_back(dir).x * (1.0 if local.x >= 0.0 else -1.0)
		else:
			rate = turn_back(dir).y * (1.0 if local.y >= 0.0 else -1.0)
		return 0.0 if rate < -1.0e-9 else INF
	var span: Vector2 = _clip(local, turn_back(dir), reach)
	if span.x == INF or span.x < 0.0:
		return INF
	return span.x


## The parameters (enter, exit) at which the line from `from` along `dir` enters and leaves the
## footprint grown by `radius`, both INF when it never does. The values are distances for a unit
## `dir`; enter is negative when `from` is inside.
func line_span(from: Vector2, dir: Vector2, radius: float) -> Vector2:
	return _clip(to_local(from), turn_back(dir), half_size + Vector2(radius, radius))


func _clip(local: Vector2, heading: Vector2, reach: Vector2) -> Vector2:
	var t_in: float = -INF
	var t_out: float = INF
	for axis: int in 2:
		var o: float = local[axis]
		var d: float = heading[axis]
		var h: float = reach[axis]
		if absf(d) < 1.0e-12:
			if absf(o) >= h:
				return Vector2(INF, INF)
			continue
		var a: float = (-h - o) / d
		var b: float = (h - o) / d
		t_in = maxf(t_in, minf(a, b))
		t_out = minf(t_out, maxf(a, b))
	if t_out - t_in <= 1.0e-9 or t_out <= 1.0e-9:
		return Vector2(INF, INF)
	return Vector2(t_in, t_out)
