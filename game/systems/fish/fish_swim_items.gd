class_name FishSwimItems
extends RefCounted
## The placed items in the steering of the fish (ADR 0016 rules 4 and 6, Amendment 3): which items
## are near a fish and whether it can swim over them (only an item below its whole reachable band),
## the repulsion and go-around side terms of the wish, the free distance ahead for braking, the
## free target filter (in sight or with a route) with its fallback and the last-resort clamp out of
## a box. Pure, no Node; FishSwimSim owns one and calls it only while the world has items, so with
## none the steering and its random draws are the #35 ones.

## The turns (radians) a fallback tries, from the way away from the items.
const _FALLBACK_TURNS: Array[float] = [
	0.0, PI * 0.25, -PI * 0.25, PI * 0.5, -PI * 0.5, PI * 0.75, -PI * 0.75, PI
]

## The shares of its length a fallback tries (see `fallback`).
const _FALLBACK_LENGTHS: Array[float] = [1.0, 0.7, 0.45]

## A gap is open when its width exceeds two avoidance radii by more than this (metres).
const _WIDTH_TOLERANCE_M: float = 1.0e-4

## Simulation time in seconds (the hold time of a chosen side); FishSwimSim advances it.
var clock: float = 0.0
## The target `target_ok` accepted.
var checked: Vector3 = Vector3.ZERO
## Set by `refresh` when a cruising fish holds a target it has no route to (the sim replaces it).
var route_lost: bool = false
var _tuning: FishSwimTuning = null
var _gap_push: Vector2 = Vector2.ZERO
var _scratch: FishSwimLimits.Vertical = FishSwimLimits.Vertical.new()
var _masks: Dictionary[StringName, PackedByteArray] = {}
## Per species key: the open-gap geometry of item pairs (see `_pair_geometry`), filled lazily.
var _pairs: Dictionary[StringName, Dictionary] = {}
var _route_cache: FishSwimRoute.Cache = FishSwimRoute.Cache.new()
var _zeros: PackedByteArray = PackedByteArray()
var _mask_world: FishSwimWorld = null
var _mask_obstacles: FishSwimObstacles = null


func _init(tuning: FishSwimTuning) -> void:
	_tuning = tuning


## The items near a fish, whether it may pass over each, and whether it is pressed deep into the
## grown footprint of one it cannot pass over (then it swims out to the nearest free point).
func refresh(world: FishSwimWorld, f: FishSwimMember) -> void:
	f.items.clear()
	f.gap_marks = PackedByteArray()
	f.item_pass.clear()
	f.escaping = false
	f.goal_blocked = false
	route_lost = false
	if world == null or world.obstacles.is_empty():
		return
	var obstacles: FishSwimObstacles = world.obstacles
	if not f.landed_under.is_empty():
		_drop_left(obstacles, f)
	var p: FishSwimParams = f.params
	var t: FishSwimTuning = _tuning
	var pos: Vector3 = f.position
	var plan: Vector2 = Vector2(pos.x, pos.z)
	var reach: float = (
		p.item_radius_m
		+ t.item_avoid_reach_bl * p.body_length_m * t.item_creep_zone_factor
		+ f.speed * t.look_ahead_s
	)
	var gate: float = p.item_radius_m * t.item_gate_ratio
	var tolerance: float = p.item_radius_m * t.item_escape_depth_ratio
	var mask: PackedByteArray = passable_mask(world, p)
	var deepest: FishSwimObstacle = null
	var deepest_depth: float = tolerance + t.item_tight_margin_m
	for index: int in obstacles.size():
		var item: FishSwimObstacle = obstacles.get_at(index)
		if item.plan_distance(plan) > reach:
			continue
		var can_pass: bool = mask[index] == 1
		f.items.append(index)
		f.item_pass.append(1 if can_pass else 0)
		if not can_pass and not f.landed_under.has(item.uid):
			var depth: float = item.grown_depth(plan, gate)
			if depth > deepest_depth:
				deepest = item
				deepest_depth = depth
				f.escaping = true
	var aim: Vector3 = f.target
	if f.has_override and f.detour_left <= 0.0:
		aim = f.override_goal
	var sight: PackedByteArray = sight_mask(world, f)
	f.goal_blocked = obstacles.segment_blocked(pos, aim, gate, tolerance, sight)
	if f.escaping:
		_find_escape(world, f, deepest)
	_refresh_route(world, f, aim)


## The escape goal of a fish deep inside the grown footprint of an item it cannot pass over: the
## nearest free point, or (when that is the fish's own position, free only by height) the point just
## outside the gated footprint of `deepest`, across its nearest face, kept at the fish's height.
func _find_escape(world: FishSwimWorld, f: FishSwimMember, deepest: FishSwimObstacle) -> void:
	var p: FishSwimParams = f.params
	var t: FishSwimTuning = _tuning
	var pos: Vector3 = f.position
	# A fish that has stopped (held by a box between it and a stale goal) looks again from where it is.
	if (
		f.escape_from.is_finite()
		and f.speed >= p.stuck_speed_m_s
		and pos.distance_to(f.escape_from) < p.item_radius_m * t.item_escape_refresh_ratio
	):
		return
	var goal: Vector3 = FishSwimLimits.nearest_valid(
		world, p, pos, t.wall_margin_m, t.band_inset_m, _scratch, t, true
	)
	if goal.distance_to(pos) < 1.0e-5:
		goal = _outside_point(world, f, deepest)
	f.escape_goal = goal
	f.escape_from = pos


## The point just outside the grown footprint of `item` across its nearest face, clamped to the soft
## glass, at the height of the fish.
func _outside_point(world: FishSwimWorld, f: FishSwimMember, item: FishSwimObstacle) -> Vector3:
	var p: FishSwimParams = f.params
	var reach: Vector2 = item.half_size + Vector2.ONE * (p.item_radius_m * _tuning.item_gate_ratio)
	var local: Vector2 = item.to_local(Vector2(f.position.x, f.position.z))
	if reach.x - absf(local.x) < reach.y - absf(local.y):
		local.x = (1.0 if local.x >= 0.0 else -1.0) * (reach.x + _WIDTH_TOLERANCE_M)
	else:
		local.y = (1.0 if local.y >= 0.0 else -1.0) * (reach.y + _WIDTH_TOLERANCE_M)
	var spot: Vector2 = item.to_plan(local)
	var radius: float = p.extents.horizontal_radius_m
	var limit_x: float = maxf(
		FishSwimLimits.half_extent(world.interior_size_m.x, radius) - _tuning.wall_margin_m, 0.0
	)
	var limit_z: float = maxf(
		FishSwimLimits.half_extent(world.interior_size_m.z, radius) - _tuning.wall_margin_m, 0.0
	)
	return Vector3(
		clampf(spot.x, -limit_x, limit_x), f.position.y, clampf(spot.y, -limit_z, limit_z)
	)


## Keeps the route of the fish in step with its goal (ADR 0016 Amendment 4): none while the goal is
## in sight; planned when the goal is blocked and there is no route for it yet or its next waypoint
## is out of sight. A fish that is escaping keeps what it has (it seeks the escape goal).
func _refresh_route(world: FishSwimWorld, f: FishSwimMember, aim: Vector3) -> void:
	if not f.goal_blocked:
		f.route.clear()
		f.route_off = false
		return
	if f.escaping:
		return
	# The route follows what the species may swim over, also for an override fish (whose line of
	# sight treats no item as passable): a low stone in its band is no reason for a detour.
	var sight: PackedByteArray = passable_mask(world, f.params)
	var plan: Vector2 = Vector2(f.position.x, f.position.z)
	if f.route_goal == aim and not f.route.is_empty():
		var waypoint: Vector2 = f.route[mini(f.route_index, f.route.size() - 1)]
		if _in_sight(world, f, waypoint, sight):
			return
	f.route_goal = aim
	f.route_index = 0
	var out: PackedVector2Array = PackedVector2Array()
	_sync(world)
	var found: bool = FishSwimRoute.plan(
		world, f.params, _tuning, sight, plan, Vector2(aim.x, aim.z), out, _route_cache
	)
	f.route = out if found else PackedVector2Array()
	route_lost = (
		not found and f.mode == FishSwimState.Mode.CRUISE and not f.has_override and aim == f.target
	)


func _in_sight(
	world: FishSwimWorld, f: FishSwimMember, spot: Vector2, sight: PackedByteArray
) -> bool:
	var p: FishSwimParams = f.params
	return not world.obstacles.segment_blocked(
		f.position,
		Vector3(spot.x, f.position.y, spot.y),
		p.item_radius_m * _tuning.item_gate_ratio,
		p.item_radius_m * _tuning.item_escape_depth_ratio,
		sight
	)


## The point the fish seeks while it follows a route to `goal`: the next waypoint at the height of
## the goal. The index moves on when the waypoint is reached (item_route_reach_bl body lengths) or
## the one after it is in sight. The goal itself when the fish has no route to it, or while the
## current leg (fish to next waypoint) threads an open gap (`route_off`: the gap steering takes the
## fish through it).
func seek_point(world: FishSwimWorld, f: FishSwimMember, goal: Vector3) -> Vector3:
	f.route_off = false
	if f.route.is_empty() or f.route_goal != goal:
		return goal
	var sight: PackedByteArray = passable_mask(world, f.params)
	var plan: Vector2 = Vector2(f.position.x, f.position.z)
	var reach: float = _tuning.item_route_reach_bl * f.params.body_length_m
	var last: int = f.route.size() - 1
	f.route_index = clampi(f.route_index, 0, last)
	while f.route_index < last:
		var spot: Vector2 = f.route[f.route_index]
		var after: Vector2 = f.route[f.route_index + 1]
		if plan.distance_to(spot) > reach and not _in_sight(world, f, after, sight):
			break
		f.route_index += 1
	var next: Vector2 = f.route[f.route_index]
	if _threads_gap(world, f, plan, next):
		f.route_off = true
		return goal
	return Vector3(next.x, goal.y, next.y)


## The length of the route after the next waypoint (the way from it to the goal), 0 with no route.
func route_rest(f: FishSwimMember) -> float:
	var rest: float = 0.0
	for k: int in range(f.route_index, f.route.size() - 1):
		rest += f.route[k].distance_to(f.route[k + 1])
	return rest


## True when the leg from the fish to `next` crosses the open segment of a pair `_open_gaps` would
## mark from the fish's position (same predicate: `_near_flags`, `_pair_geometry`,
## `_passes_through`).
func _threads_gap(world: FishSwimWorld, f: FishSwimMember, plan: Vector2, next: Vector2) -> bool:
	var leg: Vector2 = next - plan
	var length: float = leg.length()
	if length < 1.0e-9 or f.items.size() < 2:
		return false
	var way: Vector2 = leg / length
	var reach: float = f.params.item_radius_m + _tuning.item_avoid_reach_bl * f.params.body_length_m
	var near: PackedByteArray = _near_flags(world, f, plan, f.position.y, reach)
	for a: int in f.items.size():
		if near[a] == 0:
			continue
		for b: int in range(a + 1, f.items.size()):
			if near[b] == 0:
				continue
			var pair: PackedVector2Array = _pair_geometry(world, f, f.items[a], f.items[b])
			if pair.is_empty():
				continue
			var span: Vector2 = pair[1] - pair[0]
			var width: float = span.length()
			if _passes_through(plan, way, pair[0], span / width, width, minf(reach, length)):
				return true
	return false


## One flag per near item of the fish: 1 when the item is an obstacle at height `y` and within
## `reach` of `plan`, the conditions `_open_gaps` and `_threads_gap` need of both items of a pair.
func _near_flags(
	world: FishSwimWorld, f: FishSwimMember, plan: Vector2, y: float, reach: float
) -> PackedByteArray:
	var flags: PackedByteArray = PackedByteArray()
	flags.resize(f.items.size())
	for k: int in f.items.size():
		if (
			is_obstacle(world, f, k, y)
			and world.obstacles.get_at(f.items[k]).plan_distance(plan) <= reach
		):
			flags[k] = 1
	return flags


## The nearest points of two items (obstacle indices `index_a` < `index_b`; first, then second) when
## they form an open gap: farther apart than twice the radius and grown apart; empty otherwise.
## Depends on the pair and the species radius only, so it is kept per species until the world or
## its obstacle set changes. The reach of the fish is tested by the caller (`_near_flags`).
func _pair_geometry(
	world: FishSwimWorld, f: FishSwimMember, index_a: int, index_b: int
) -> PackedVector2Array:
	_sync(world)
	var table: Dictionary = _pairs.get(f.params.species_key, {})
	if table.is_empty():
		_pairs[f.params.species_key] = table
	var key: int = index_a * 65536 + index_b
	if table.has(key):
		return table[key]
	var first: FishSwimObstacle = world.obstacles.get_at(index_a)
	var second: FishSwimObstacle = world.obstacles.get_at(index_b)
	var near_a: Vector2 = first.closest_point(second.centre)
	var near_b: Vector2 = second.closest_point(near_a)
	near_a = first.closest_point(near_b)
	var pair: PackedVector2Array = PackedVector2Array()
	var radius: float = f.params.item_radius_m
	if (
		near_a.distance_to(near_b) > 2.0 * radius + _WIDTH_TOLERANCE_M
		and first.grown_apart(second, radius)
	):
		pair = PackedVector2Array([near_a, near_b])
	table[key] = pair
	return pair


## Forgets the landed-under items whose grown footprint the fish has left (or that are gone).
func _drop_left(obstacles: FishSwimObstacles, f: FishSwimMember) -> void:
	var plan: Vector2 = Vector2(f.position.x, f.position.z)
	var gate: float = f.params.item_radius_m * _tuning.item_gate_ratio
	var keep: Dictionary[String, bool] = {}
	for index: int in obstacles.size():
		var item: FishSwimObstacle = obstacles.get_at(index)
		if f.landed_under.has(item.uid) and item.inside_grown(plan, gate):
			keep[item.uid] = true
	f.landed_under = keep


## 1 for every item of the world the fish may swim over, 0 for the others: the item lies below the
## whole reachable band of the fish, `band_min - band_margin_m >= top + r_v`, where band_min is the
## smallest band bottom over the footprint grown by the horizontal radius (the centre and the four
## grown corners). Computed once per species for a world and its obstacle set (a new world or set
## starts again).
func passable_mask(world: FishSwimWorld, p: FishSwimParams) -> PackedByteArray:
	_sync(world)
	if _masks.has(p.species_key):
		return _masks[p.species_key]
	var mask: PackedByteArray = PackedByteArray()
	for index: int in world.obstacles.size():
		var item: FishSwimObstacle = world.obstacles.get_at(index)
		var bottom: float = _band_bottom(world, p, item)
		var need: float = item.top_m + p.item_radius_v_m
		mask.append(1 if bottom - _tuning.band_margin_m >= need else 0)
	_masks[p.species_key] = mask
	return mask


## Drops what is cached per world and obstacle set (masks, pair geometry, routes) when either is
## new.
func _sync(world: FishSwimWorld) -> void:
	if world == _mask_world and world.obstacles == _mask_obstacles:
		return
	_masks.clear()
	_pairs.clear()
	_route_cache.entries.clear()
	_mask_world = world
	_mask_obstacles = world.obstacles


## The mask for the line of sight of a fish: an overriding fish ignores its band (ADR 0015 rule 7),
## so for it no item is passable.
func sight_mask(world: FishSwimWorld, f: FishSwimMember) -> PackedByteArray:
	if f.mode != FishSwimState.Mode.OVERRIDE:
		return passable_mask(world, f.params)
	if _zeros.size() != world.obstacles.size():
		_zeros = PackedByteArray()
		_zeros.resize(world.obstacles.size())
	return _zeros


## The smallest bottom of the band of the fish over the footprint of the item grown by its radius.
func _band_bottom(world: FishSwimWorld, p: FishSwimParams, item: FishSwimObstacle) -> float:
	var radius: float = p.extents.horizontal_radius_m
	var limit_x: float = FishSwimLimits.half_extent(world.interior_size_m.x, radius)
	var limit_z: float = FishSwimLimits.half_extent(world.interior_size_m.z, radius)
	var grown: Vector2 = item.half_size + Vector2(radius, radius)
	var spots: Array[Vector2] = [
		item.centre,
		item.to_plan(Vector2(grown.x, grown.y)),
		item.to_plan(Vector2(grown.x, -grown.y)),
		item.to_plan(Vector2(-grown.x, grown.y)),
		item.to_plan(Vector2(-grown.x, -grown.y)),
	]
	var lowest: float = INF
	for spot: Vector2 in spots:
		FishSwimLimits.vertical(
			world, p, clampf(spot.x, -limit_x, limit_x), clampf(spot.y, -limit_z, limit_z), _scratch
		)
		lowest = minf(lowest, _scratch.min_y)
	return lowest


## Records the items a fish is over, at or above top + r_v, inside the footprint grown by the gated
## radius of an item it cannot pass over: the item landed under it (set_obstacles, a new fish).
## `is_obstacle` frees the fish of exactly these items, until `refresh` sees it leave that grown
## footprint. A fish that arrives from the side is never recorded. An item that is the same in
## `before` (the set that was replaced) did not land: a fish braking at its stop line may sit a
## hair inside the grown footprint, and an unchanged item keeps the record it had (or none).
func note_landed(world: FishSwimWorld, f: FishSwimMember, before: FishSwimObstacles = null) -> void:
	var kept: Dictionary[String, bool] = {}
	var old: Dictionary[String, bool] = f.landed_under
	f.landed_under = kept
	if world == null or world.obstacles.is_empty():
		return
	var p: FishSwimParams = f.params
	var plan: Vector2 = Vector2(f.position.x, f.position.z)
	var gate: float = p.item_radius_m * _tuning.item_gate_ratio
	var mask: PackedByteArray = passable_mask(world, p)
	for index: int in world.obstacles.size():
		var item: FishSwimObstacle = world.obstacles.get_at(index)
		if before != null and _was_there(before, item):
			if old.has(item.uid):
				kept[item.uid] = true
			continue
		var line: float = item.top_m + p.item_radius_v_m
		if mask[index] == 0 and f.position.y >= line and item.inside_grown(plan, gate):
			kept[item.uid] = true


## True when `item` (same shape) was already in `before`.
func _was_there(before: FishSwimObstacles, item: FishSwimObstacle) -> bool:
	for index: int in before.size():
		if item.same_shape(before.get_at(index)):
			return true
	return false


## True when item `k` of the near list is an obstacle for the fish at height `y`: always for an
## item it cannot pass over, for one it can pass only while the fish is below top + r_v (outside the
## band clamp: the recovery ease, or a fish outside its band after a world change). The one
## exception is an item that landed under the fish (`note_landed`): it is free of it while it is
## still inside that grown footprint, so it can swim off, and `push_out` keeps it from sinking in.
## A fish that arrives from the side has no such record: the item is an obstacle at every height.
func is_obstacle(world: FishSwimWorld, f: FishSwimMember, k: int, y: float) -> bool:
	var item: FishSwimObstacle = world.obstacles.get_at(f.items[k])
	if f.item_pass[k] == 1:
		return y < item.top_m + f.params.item_radius_v_m
	return not f.landed_under.has(item.uid)


## True while a fish is over the grown footprint of an item it cannot pass over that landed under it
## (`landed_under`), at or above top + r_v: nothing holds or slows it, the item only pushes it off
## sideways, and `push_out` keeps it from sinking in.
func _is_over(f: FishSwimMember, item: FishSwimObstacle, plan: Vector2, can_pass: bool) -> bool:
	if can_pass or not f.landed_under.has(item.uid):
		return false
	if f.position.y < item.top_m + f.params.item_radius_v_m:
		return false
	var p: FishSwimParams = f.params
	var gate: float = p.item_radius_m * _tuning.item_gate_ratio
	var tolerance: float = p.item_radius_m * _tuning.item_escape_depth_ratio
	return item.grown_depth(plan, gate) > tolerance


## True while a fish that is escaping is deep inside the grown footprint of an item it cannot pass
## over (at any height: it is braked only by the box).
func _is_deep(f: FishSwimMember, item: FishSwimObstacle, plan: Vector2, can_pass: bool) -> bool:
	if not f.escaping or can_pass:
		return false
	var p: FishSwimParams = f.params
	var gate: float = p.item_radius_m * _tuning.item_gate_ratio
	var tolerance: float = p.item_radius_m * _tuning.item_escape_depth_ratio
	# A fish a hair past its stop line (braking) is still braked toward the item.
	return item.grown_depth(plan, gate) > tolerance + _tuning.item_tight_margin_m


## The travel direction of a fish on a stop line (second change list, item 2). Near an item it
## cannot pass over, a fish on one face of the stop rectangle (inside it, or within
## `item_tight_margin_m` outside across one face while inside the slab of the other axis) whose
## heading points into that face by at most `glass_glide_sin` loses the part into the face and keeps
## its length. Steeper headings, corners, fish deep in or over an item are left to the brake.
## Returns (dx, dz).
func glide(world: FishSwimWorld, f: FishSwimMember, pos: Vector3, dx: float, dz: float) -> Vector2:
	var dir: Vector2 = Vector2(dx, dz)
	var length: float = dir.length()
	if length < 1.0e-9:
		return dir
	var p: FishSwimParams = f.params
	var t: FishSwimTuning = _tuning
	var stop: float = (
		p.item_radius_m * t.item_gate_ratio - p.item_radius_m * t.item_escape_depth_ratio
	)
	var plan: Vector2 = Vector2(pos.x, pos.z)
	for k: int in f.items.size():
		var item: FishSwimObstacle = world.obstacles.get_at(f.items[k])
		var can_pass: bool = f.item_pass[k] == 1
		if not is_obstacle(world, f, k, pos.y):
			continue
		if _is_deep(f, item, plan, can_pass) or _is_over(f, item, plan, can_pass):
			continue
		var local: Vector2 = item.to_local(plan)
		var reach: Vector2 = item.half_size + Vector2.ONE * maxf(stop, 0.0)
		var gaps: Vector2 = Vector2(reach.x - absf(local.x), reach.y - absf(local.y))
		var axis: int = -1
		if gaps.x > 0.0 and gaps.y > 0.0:
			axis = 0 if gaps.x < gaps.y else 1
		elif gaps.x <= 0.0 and gaps.x >= -t.item_tight_margin_m and gaps.y > 0.0:
			axis = 0
		elif gaps.y <= 0.0 and gaps.y >= -t.item_tight_margin_m and gaps.x > 0.0:
			axis = 1
		if axis < 0:
			continue
		var heading: Vector2 = item.turn_back(dir)
		var into: float = -heading[axis] * (1.0 if local[axis] >= 0.0 else -1.0)
		if into <= 0.0 or into > t.glass_glide_sin:
			continue
		heading[axis] = 0.0
		var rest: float = heading.length()
		if rest < 1.0e-9:
			continue
		dir = item.turn(heading * (length / rest))
	return dir


## Adds the item terms to the wish: repulsion inside the clearance, the part of the wish that points
## into an item ahead removed and the go-around side. Vertically it changes nothing.
func forces(
	world: FishSwimWorld, f: FishSwimMember, pos: Vector3, goal: Vector3, want: Vector3
) -> Vector3:
	var p: FishSwimParams = f.params
	var t: FishSwimTuning = _tuning
	var radius: float = p.item_radius_m
	var reach: float = t.item_avoid_reach_bl * p.body_length_m
	var plan: Vector2 = Vector2(pos.x, pos.z)
	var heading: Vector2 = Vector2(sin(f.yaw), cos(f.yaw))
	var flat: Vector2 = Vector2(want.x, want.z)
	var hold: Vector2 = Vector2.ZERO
	var faces: Vector2 = Vector2.ZERO
	var pushes: Vector2 = Vector2.ZERO
	# Something in the way within reach (the footprints, grown by the gated radius, in the heading).
	var gaps: PackedByteArray = _open_gaps(
		world, f, plan, heading, Vector2(goal.x - pos.x, goal.z - pos.z), pos.y
	)
	f.gap_marks = gaps
	pushes += _gap_push
	var blocked: bool = free_ahead(world, f, pos, heading.x, heading.y, gaps) <= radius + reach
	for k: int in f.items.size():
		var item: FishSwimObstacle = world.obstacles.get_at(f.items[k])
		if not is_obstacle(world, f, k, pos.y) or gaps[k] == 1:
			continue
		var can_pass: bool = f.item_pass[k] == 1
		var strength: float = 1.0
		var distance: float = item.plan_distance(plan)
		if distance >= radius + reach:
			continue
		var normal: Vector2 = item.outward(plan)
		var fade: float = clampf(1.0 - (distance - radius) / reach, 0.0, t.item_push_cap)
		if _is_deep(f, item, plan, can_pass) or _is_over(f, item, plan, can_pass):
			# Pressed in or over it: only the push off it (the gap pocket stays centred while it leaves).
			pushes += normal * (t.item_avoid_weight * strength * fade)
			continue
		var corner: bool = item.nearest_is_corner(plan)
		if distance < radius or (blocked and corner):
			hold += normal
		# At a corner only the sideways part holds the fish off unless something is in the way, so
		# a gap wide enough is threaded. Along a face the fish slides: the part of its wish into the
		# face fades out with the distance, the push off the face only acts close to it.
		var push: Vector2 = normal
		var weight_here: float = t.item_avoid_weight * strength * fade
		if corner and not blocked:
			push = normal - heading * normal.dot(heading)
		elif not corner:
			faces += normal * minf(fade, 1.0)
			weight_here = (
				t.item_avoid_weight
				* strength
				* clampf(
					1.0 - (distance - radius) / (reach * t.item_face_push_reach),
					0.0,
					t.item_push_cap
				)
			)
		pushes += push * weight_here
		if not corner or blocked:
			var side: float = _around_side(
				f,
				item,
				goal,
				normal,
				world.obstacles.shape_centre(f.items[k], 2.0 * radius + t.item_touch_m)
			)
			var tangent: Vector2 = Vector2(-normal.y, normal.x) * side
			pushes += tangent * (t.item_around_weight * strength * minf(fade, 1.0))
	# The part of the wish that points into the items (summed, so the order does not matter).
	if hold.length_squared() > 1.0e-12:
		var toward: Vector2 = hold.normalized()
		var into: float = flat.dot(toward)
		if into < 0.0:
			flat -= toward * into
	if faces.length_squared() > 1.0e-12:
		var across: Vector2 = faces.normalized()
		var toward_face: float = flat.dot(across)
		if toward_face < 0.0:
			flat -= across * toward_face * minf(faces.length(), 1.0)
	flat += pushes
	return Vector3(flat.x, want.y, flat.y)


## Marks (1) the near items that form an open gap the fish heads for: two footprints whose grown
## footprints do not touch (their distance is more than twice the avoidance radius) and whose open
## part (the segment between the two nearest points, shrunk by the radius at each end) the heading,
## or else the way to the goal, passes through within reach. Neither holds, pushes or slows the
## fish (a marked item still brakes for its own box); `_gap_push` is the sideways push toward the
## middle line between them (it centres an off-axis approach onto the gap).
func _open_gaps(
	world: FishSwimWorld,
	f: FishSwimMember,
	plan: Vector2,
	heading: Vector2,
	to_goal: Vector2,
	y: float
) -> PackedByteArray:
	var count: int = f.items.size()
	var marks: PackedByteArray = PackedByteArray()
	marks.resize(count)
	_gap_push = Vector2.ZERO
	if count < 2:
		return marks
	var radius: float = f.params.item_radius_m
	var reach: float = radius + _tuning.item_avoid_reach_bl * f.params.body_length_m
	var goal_way: Vector2 = Vector2.ZERO
	if to_goal.length_squared() > 1.0e-12:
		goal_way = to_goal.normalized()
	var near: PackedByteArray = _near_flags(world, f, plan, y, reach)
	for a: int in count:
		if near[a] == 0:
			continue
		for b: int in range(a + 1, count):
			if near[b] == 0:
				continue
			var pair: PackedVector2Array = _pair_geometry(world, f, f.items[a], f.items[b])
			if pair.is_empty():
				continue
			var near_a: Vector2 = pair[0]
			var near_b: Vector2 = pair[1]
			var span: Vector2 = near_b - near_a
			var width: float = span.length()
			var axis: Vector2 = span / width
			if not (
				_passes_through(plan, heading, near_a, axis, width, reach)
				or _passes_through(plan, goal_way, near_a, axis, width, reach)
			):
				continue
			marks[a] = 1
			marks[b] = 1
			var offset: float = ((near_a + near_b) * 0.5 - plan).dot(axis)
			var gain: float = clampf(offset / (_tuning.item_gap_centre_ratio * radius), -1.0, 1.0)
			_gap_push += axis * (_tuning.item_around_weight * gain)
	return marks


## True when the ray from `plan` along `way` crosses the open part of the gap segment (from `start`
## along `axis`, `width` long, shrunk by `radius` at each end) within `reach`, and the way does not
## run along the gap axis (item_gap_axis_cos).
func _passes_through(
	plan: Vector2, way: Vector2, start: Vector2, axis: Vector2, width: float, reach: float
) -> bool:
	if way.length_squared() < 1.0e-12 or absf(way.dot(axis)) > _tuning.item_gap_axis_cos:
		return false
	var denom: float = way.cross(axis)
	if absf(denom) < 1.0e-9:
		return false
	var off: Vector2 = start - plan
	var along: float = off.cross(axis) / denom
	var across: float = off.cross(way) / denom
	return along > 0.0 and along <= reach and across >= 0.0 and across <= width


## The side (+1 or -1 of the tangent of the outward normal) a fish goes round an item by: the side
## of the goal seen from the centre of the shape the item belongs to (touching items are one shape),
## on the line to the goal the way of the middle of the tank, else +1; kept for item_around_hold_s.
func _around_side(
	f: FishSwimMember, item: FishSwimObstacle, goal: Vector3, normal: Vector2, centre: Vector2
) -> float:
	if f.around_until.get(item.uid, -1.0) > clock:
		return float(f.around_sign[item.uid])
	var tangent: Vector2 = Vector2(-normal.y, normal.x)
	var to_goal: Vector2 = Vector2(goal.x, goal.z) - centre
	var along: float = tangent.dot(to_goal)
	if absf(along) < 1.0e-9:
		# On the line to the goal: go the way of the middle of the tank (more room), else +1.
		along = tangent.dot(-centre)
	var side: int = -1 if along < 0.0 else 1
	f.around_sign[item.uid] = side
	f.around_until[item.uid] = clock + _tuning.item_around_hold_s
	return float(side)


## The speed a fish may have near the items: its top speed times item_creep_fraction at the
## avoidance radius, rising to the full top speed at the edge of the reach, so a fish that is held
## back circles close to an item instead of in wide loops. INF with no item near.
func creep_cap(world: FishSwimWorld, f: FishSwimMember, pos: Vector3) -> float:
	var p: FishSwimParams = f.params
	var reach: float = _tuning.item_avoid_reach_bl * p.body_length_m
	# A fish that follows a route has a way (its next waypoint is in sight: `refresh` plans again
	# when it is not): the wide zone is for a fish with no route to its goal.
	if f.goal_blocked and f.route.is_empty():
		reach *= _tuning.item_creep_zone_factor
	var plan: Vector2 = Vector2(pos.x, pos.z)
	var cap: float = INF
	for k: int in f.items.size():
		var item: FishSwimObstacle = world.obstacles.get_at(f.items[k])
		var in_gap: bool = k < f.gap_marks.size() and f.gap_marks[k] == 1
		if (
			not is_obstacle(world, f, k, pos.y)
			or in_gap
			or _is_deep(f, item, plan, f.item_pass[k] == 1)
			or _is_over(f, item, plan, f.item_pass[k] == 1)
		):
			continue
		var share: float = clampf((item.plan_distance(plan) - p.item_radius_m) / reach, 0.0, 1.0)
		cap = minf(cap, p.top_speed_m_s * lerpf(_tuning.item_creep_fraction, 1.0, share))
	return cap


## The speed limit of the items: the braking speed for the free distance ahead along the direction
## and the creep cap near them. INF with no item near.
func speed_cap(
	world: FishSwimWorld, f: FishSwimMember, pos: Vector3, dir_x: float, dir_z: float
) -> float:
	if f.items.is_empty():
		return INF
	var p: FishSwimParams = f.params
	var braking: float = sqrt(
		2.0 * p.accel_max * maxf(free_ahead(world, f, pos, dir_x, dir_z, f.gap_marks), 0.0)
	)
	return minf(braking * _tuning.brake_safety, creep_cap(world, f, pos))


## The free distance ahead along a horizontal direction before the footprints (grown by the gated
## radius) of the near items stop the fish; INF when nothing is in the way.
func free_ahead(
	world: FishSwimWorld,
	f: FishSwimMember,
	from: Vector3,
	dx: float,
	dz: float,
	skip: PackedByteArray = PackedByteArray()
) -> float:
	var length: float = sqrt(dx * dx + dz * dz)
	if length < 1.0e-9:
		return INF
	var p: FishSwimParams = f.params
	var gate: float = p.item_radius_m * _tuning.item_gate_ratio
	var tolerance: float = p.item_radius_m * _tuning.item_escape_depth_ratio
	var plan: Vector2 = Vector2(from.x, from.z)
	var dir: Vector2 = Vector2(dx, dz) / length
	var best: float = INF
	for k: int in f.items.size():
		var item: FishSwimObstacle = world.obstacles.get_at(f.items[k])
		var can_pass: bool = f.item_pass[k] == 1
		if not is_obstacle(world, f, k, from.y):
			continue
		var over: bool = _is_over(f, item, plan, can_pass)
		if over and item.inside_grown(plan, 0.0):
			continue
		if over or _is_deep(f, item, plan, can_pass) or (not skip.is_empty() and skip[k] == 1):
			# On its way out of the clearance, over it, or threading a gap: only the box stops it.
			var margin: float = _tuning.item_tight_margin_m
			best = minf(best, item.brake_distance(plan, dir, margin, 0.0))
			continue
		best = minf(best, item.brake_distance(plan, dir, gate, tolerance))
	return best


## True when a target is free of the items and the fish sees it (the straight way does not cross a
## grown footprint of an item it cannot pass over) or has a route to it (FishSwimRoute); the
## accepted target is in checked and its route is stored for the fish. `min_distance` (plan) is the
## least distance from the fish (the stuck rule asks for one body length); a target within one body
## length of `avoid` (the target the stuck rule gave up) is not accepted.
func target_ok(
	world: FishSwimWorld,
	f: FishSwimMember,
	target: Vector3,
	min_distance: float = 0.0,
	avoid: Vector3 = Vector3.INF
) -> bool:
	var p: FishSwimParams = f.params
	if min_distance > 0.0 and _flat(f.position, target) < min_distance - 1.0e-6:
		return false
	if avoid.is_finite() and _flat(avoid, target) < p.body_length_m:
		return false
	var obstacles: FishSwimObstacles = world.obstacles
	var gate: float = p.item_radius_m * _tuning.item_gate_ratio
	if obstacles.blocking(target, gate, p.item_radius_v_m) >= 0:
		return false
	var mask: PackedByteArray = sight_mask(world, f)
	var spot: Vector2 = Vector2(target.x, target.z)
	for index: int in obstacles.size():
		if mask[index] == 0 and obstacles.get_at(index).inside_grown(spot, gate):
			return false
	var tolerance: float = p.item_radius_m * _tuning.item_escape_depth_ratio
	var out: PackedVector2Array = PackedVector2Array()
	if obstacles.segment_blocked(f.position, target, gate, tolerance, mask):
		var plan: Vector2 = Vector2(f.position.x, f.position.z)
		_sync(world)
		if not FishSwimRoute.plan(world, p, _tuning, mask, plan, spot, out, _route_cache):
			return false
		f.route = out
	else:
		f.route = PackedVector2Array()
	f.route_goal = target
	f.route_index = 0
	checked = target
	return true


## The hop of an overridden fish round its goal, or when that is not free and in sight (and neither
## are a few random hops) the fallback point away from the items that hold the fish (only when none
## of the draws has a route).
func free_hop(
	world: FishSwimWorld,
	f: FishSwimMember,
	goal: Vector3,
	first: Vector3,
	hop: float,
	rng: RandomNumberGenerator
) -> Vector3:
	if target_ok(world, f, first):
		return checked
	for _try: int in range(1, _tuning.unstick_target_tries):
		var angle: float = rng.randf() * TAU
		var tried: Vector3 = goal + Vector3(sin(angle) * hop, 0.0, cos(angle) * hop)
		if target_ok(world, f, tried):
			return checked
	return fallback(world, f, first)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## A point a little way off the items that hold the fish, along their mean outward normal (back
## along the heading when they cancel), made free: the target when no draw was free and in sight.
func fallback(
	world: FishSwimWorld, f: FishSwimMember, first: Vector3, avoid: Vector3 = Vector3.INF
) -> Vector3:
	var p: FishSwimParams = f.params
	# A fish that is itself inside the grown footprint of an item goes to the nearest free point.
	# (A fish that is only outside the soft glass limits is no reason for it: that would give a target
	# a few centimetres away.)
	var gate: float = p.item_radius_m * _tuning.item_gate_ratio
	var here: Vector3 = FishSwimLimits.nearest_valid(
		world, p, f.position, _tuning.wall_margin_m, _tuning.band_inset_m, _scratch, _tuning, true
	)
	var inside: bool = world.obstacles.blocking(f.position, gate, p.item_radius_v_m) >= 0
	if here.distance_to(f.position) > 1.0e-5 and (inside or absf(here.y - f.position.y) > 1.0e-5):
		return here
	var plan: Vector2 = Vector2(f.position.x, f.position.z)
	var reach: float = p.item_radius_m + _tuning.item_avoid_reach_bl * p.body_length_m
	var away: Vector2 = Vector2.ZERO
	for index: int in f.items:
		var item: FishSwimObstacle = world.obstacles.get_at(index)
		if item.plan_distance(plan) < reach:
			away += item.outward(plan)
	if away.length_squared() < 1.0e-6:
		if f.items.is_empty():
			return first
		away = -Vector2(sin(f.yaw), cos(f.yaw))
	away = away.normalized()
	# The way away first, then turned by 45 degree steps to either side, for a long way and then
	# shorter ones: the first point at least one body length from the fish that is free and has a
	# route is the target (a point pulled back by the glass or an item is no target, the stuck rule
	# would fire again at once). Failing that (a sealed pocket) the plain point.
	var length: float = reach + p.body_length_m
	for scale: float in _FALLBACK_LENGTHS:
		for turn: float in _FALLBACK_TURNS:
			var way: Vector2 = away.rotated(turn)
			var spot: Vector3 = f.position + Vector3(way.x, 0.0, way.y) * (length * scale)
			var made: Vector3 = FishSwimLimits.nearest_valid(
				world, p, spot, _tuning.wall_margin_m, _tuning.band_inset_m, _scratch, _tuning, true
			)
			var moved: float = _flat(made, f.position)
			if moved < p.body_length_m - 1.0e-6:
				continue
			if target_ok(world, f, made, 0.0, avoid):
				return checked
	if _corner_target(world, f, avoid):
		return checked
	return FishSwimLimits.nearest_valid(
		world,
		p,
		f.position + Vector3(away.x, 0.0, away.y) * length,
		_tuning.wall_margin_m,
		_tuning.band_inset_m,
		_scratch,
		_tuning,
		true
	)


## Looks for a free corner of the space the fish sees (the route planner vertices) for a target
## when no point away from the items had a route (a sealed pocket): in sight, one body length
## from the fish, not near `avoid`; the larger distance from `avoid` first. The winner is left in
## `checked`.
func _corner_target(world: FishSwimWorld, f: FishSwimMember, avoid: Vector3) -> bool:
	var p: FishSwimParams = f.params
	var plan: Vector2 = Vector2(f.position.x, f.position.z)
	var mask: PackedByteArray = sight_mask(world, f)
	var gate: float = p.item_radius_m * _tuning.item_gate_ratio
	var tolerance: float = p.item_radius_m * _tuning.item_escape_depth_ratio
	var spots: Array[Vector3] = []
	var scores: Array[float] = []
	for corner: Vector2 in FishSwimRoute.vertices(world, p, _tuning, mask, plan, plan):
		var spot: Vector3 = FishSwimLimits.nearest_valid(
			world,
			p,
			Vector3(corner.x, f.position.y, corner.y),
			_tuning.wall_margin_m,
			_tuning.band_inset_m,
			_scratch,
			_tuning,
			true
		)
		var away: float = _flat(f.position, spot)
		if away < p.body_length_m - 1.0e-6:
			continue
		if world.obstacles.segment_blocked(f.position, spot, gate, tolerance, mask):
			continue
		var apart: float = 0.0
		if avoid.is_finite():
			apart = _flat(avoid, spot)
			if apart < p.body_length_m:
				continue
		spots.append(spot)
		scores.append(apart)
	while not spots.is_empty():
		var best: int = 0
		for k: int in range(1, spots.size()):
			if scores[k] > scores[best]:
				best = k
		var chosen: Vector3 = spots[best]
		spots.remove_at(best)
		scores.remove_at(best)
		if target_ok(world, f, chosen):
			return true
	return false


## A contact push (fish against fish) never carries a fish onto the footprint of an item it cannot
## pass over and has no record of (`landed_under`): the horizontal part of the push is dropped for
## it. A fish already over a footprint is left alone.
func keep_off(world: FishSwimWorld, f: FishSwimMember, next: Vector3) -> Vector3:
	var from_plan: Vector2 = Vector2(f.position.x, f.position.z)
	var to_plan: Vector2 = Vector2(next.x, next.z)
	for k: int in f.items.size():
		if f.item_pass[k] == 1:
			continue
		var item: FishSwimObstacle = world.obstacles.get_at(f.items[k])
		if (
			not f.landed_under.has(item.uid)
			and item.inside_grown(to_plan, 0.0)
			and not item.inside_grown(from_plan, 0.0)
		):
			return Vector3(f.position.x, next.y, f.position.z)
	return next


## True when the fish needs the recovery ease: its centre is inside a box or only skims over one
## it may pass over, or (an item it cannot pass over) is in the box grown upward by r_v, below
## top + r_v over the bare footprint. A fish at or above top + r_v is never caught here.
func needs_ease(world: FishSwimWorld, f: FishSwimMember) -> bool:
	var obstacles: FishSwimObstacles = world.obstacles
	var mask: PackedByteArray = passable_mask(world, f.params)
	for index: int in obstacles.clipped(f.position, f.params.item_radius_v_m):
		if mask[index] == 0:
			return true
		if f.position.y < obstacles.get_at(index).top_m:
			return true
	return false


## The lowest height the descent of a recorded fish may reach: top + r_v of the highest landed-under
## item whose bare footprint holds its plan point; -INF when there is none.
func descent_floor(world: FishSwimWorld, f: FishSwimMember, pos: Vector3) -> float:
	var floor_y: float = -INF
	if f.landed_under.is_empty():
		return floor_y
	var plan: Vector2 = Vector2(pos.x, pos.z)
	for index: int in world.obstacles.size():
		var item: FishSwimObstacle = world.obstacles.get_at(index)
		if f.landed_under.has(item.uid) and item.inside_grown(plan, 0.0):
			floor_y = maxf(floor_y, item.top_m + f.params.item_radius_v_m)
	return floor_y


## A centre that stepped into a box is put back outside (the last resort; the steering keeps the
## fish out). It never lifts a fish and never touches its pitch: a fish coming down onto the item
## stops sinking, one coming from the side is pushed out sideways. A fish that already was inside is
## left alone: it is on its way out.
func push_out(
	world: FishSwimWorld, f: FishSwimMember, next: Vector3, _v: FishSwimLimits.Vertical
) -> Vector3:
	var obstacles: FishSwimObstacles = world.obstacles
	var margin: float = _tuning.item_tight_margin_m
	var from_plan: Vector2 = Vector2(f.position.x, f.position.z)
	var floor_y: float = descent_floor(world, f, next)
	if floor_y > -INF:
		# Over an item that landed under it: the descent stops at top + r_v (never lifts the fish).
		next.y = maxf(next.y, minf(f.position.y, floor_y))
	for index: int in obstacles.size():
		var item: FishSwimObstacle = obstacles.get_at(index)
		if not item.contains(next) or item.contains(f.position):
			continue
		if f.position.y >= item.top_m and item.inside_grown(from_plan, 0.0):
			next.y = maxf(next.y, minf(f.position.y, item.top_m + margin))
			continue
		var local: Vector2 = item.to_local(Vector2(next.x, next.z))
		var gap_u: float = item.half_size.x - absf(local.x)
		var gap_v: float = item.half_size.y - absf(local.y)
		if gap_u < gap_v:
			local.x = (1.0 if local.x >= 0.0 else -1.0) * (item.half_size.x + margin)
		else:
			local.y = (1.0 if local.y >= 0.0 else -1.0) * (item.half_size.y + margin)
		var plan: Vector2 = item.to_plan(local)
		next.x = clampf(plan.x, -f.hard.x, f.hard.x)
		next.z = clampf(plan.y, -f.hard.y, f.hard.y)
	return next
