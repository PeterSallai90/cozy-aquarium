class_name FishSwimItems
extends RefCounted
## The placed items in the steering of the fish (ADR 0016 rules 4 and 6): which items are near a
## fish and whether it can swim over them, the repulsion, go-around side and climb terms of the
## wish, the free distance ahead for braking, the free-and-visible target filter with its fallback
## and the last-resort clamp out of a box. Pure, no Node; FishSwimSim owns one and calls it only
## while the world has items, so with none the steering and its random draws are the #35 ones.

## Simulation time in seconds (the hold time of a chosen side); FishSwimSim advances it.
var clock: float = 0.0
## The target `target_ok` accepted (lifted over a low item when needed).
var checked: Vector3 = Vector3.ZERO
var _tuning: FishSwimTuning = null
var _scratch: FishSwimLimits.Vertical = FishSwimLimits.Vertical.new()


func _init(tuning: FishSwimTuning) -> void:
	_tuning = tuning


## The items near a fish, whether it may pass over each, and whether it is pressed deep into the
## grown footprint of one it cannot pass over (then it swims out to the nearest free point).
func refresh(world: FishSwimWorld, f: FishSwimMember) -> void:
	f.items.clear()
	f.item_pass.clear()
	f.escaping = false
	var was_holding: bool = f.gap_hold
	f.goal_blocked = false
	if world == null or world.obstacles.is_empty():
		f.gap_hold = false
		return
	var obstacles: FishSwimObstacles = world.obstacles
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
	for index: int in obstacles.size():
		var item: FishSwimObstacle = obstacles.get_at(index)
		if item.plan_distance(plan) > reach:
			continue
		var can_pass: bool = passable(world, p, item)
		f.items.append(index)
		f.item_pass.append(1 if can_pass else 0)
		if (
			not can_pass
			and pos.y < item.top_m + p.item_radius_v_m
			and item.grown_depth(plan, gate) > tolerance
		):
			f.escaping = true
	f.gap_hold = false
	if not f.items.is_empty() or was_holding:
		var aim: Vector3 = f.target
		if f.has_override and f.detour_left <= 0.0:
			aim = f.override_goal
		f.goal_blocked = obstacles.segment_blocked(pos, aim, gate, p.item_radius_v_m, tolerance)
		# A closed gap on the line to the goal (open at radius 0, shut at the gated radius) is held
		# from the point where the fish met it, so a sideways drift does not end the hold.
		var from: Vector2 = plan
		if was_holding and aim.distance_to(f.hold_goal) < 1.0e-6:
			from = f.hold_from
		var origin: Vector3 = Vector3(from.x, pos.y, from.y)
		f.gap_hold = obstacles.segment_in_gap(origin, aim, gate, p.item_radius_v_m, tolerance)
		if f.gap_hold:
			f.hold_from = from
			f.hold_goal = aim
	if not f.escaping:
		return
	var goal: Vector3 = FishSwimLimits.nearest_valid(
		world, p, pos, t.wall_margin_m, t.band_inset_m, _scratch, t, true
	)
	if goal.distance_to(pos) < 1.0e-5:
		f.escaping = false
		return
	f.escape_goal = goal


## True when the fish may swim over the item: its top plus the vertical radius is within the band
## of the fish at the item.
func passable(world: FishSwimWorld, p: FishSwimParams, item: FishSwimObstacle) -> bool:
	var radius: float = p.extents.horizontal_radius_m
	var limit_x: float = FishSwimLimits.half_extent(world.interior_size_m.x, radius)
	var limit_z: float = FishSwimLimits.half_extent(world.interior_size_m.z, radius)
	FishSwimLimits.vertical(
		world,
		p,
		clampf(item.centre.x, -limit_x, limit_x),
		clampf(item.centre.y, -limit_z, limit_z),
		_scratch
	)
	return item.top_m + p.item_radius_v_m <= _scratch.max_y


## How much an item pushes a fish at height `y`: 1 for an item it cannot pass over, down to 0 for
## a low one once the fish is at its clearance height.
func weight(p: FishSwimParams, item: FishSwimObstacle, can_pass: bool, y: float) -> float:
	if not can_pass:
		return 1.0
	return clampf((item.top_m + p.item_radius_v_m - y) / p.item_radius_v_m, 0.0, 1.0)


## True while a fish is deep inside the grown footprint of an item it cannot pass over.
func is_deep(f: FishSwimMember, item: FishSwimObstacle, plan: Vector2, can_pass: bool) -> bool:
	if not f.escaping or can_pass:
		return false
	var p: FishSwimParams = f.params
	var gate: float = p.item_radius_m * _tuning.item_gate_ratio
	var tolerance: float = p.item_radius_m * _tuning.item_escape_depth_ratio
	return (
		f.position.y < item.top_m + p.item_radius_v_m and item.grown_depth(plan, gate) > tolerance
	)


## Adds the item terms to the wish: repulsion inside the clearance, the part of the wish that points
## into an item ahead removed, the go-around side, and the climb over a low item.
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
	var climb: float = 0.0
	var hold: Vector2 = Vector2.ZERO
	var faces: Vector2 = Vector2.ZERO
	var pushes: Vector2 = Vector2.ZERO
	# Something in the way within reach (the footprints, grown by the gated radius, in the heading).
	var blocked: bool = free_ahead(world, f, pos, heading.x, heading.y) <= radius + reach
	for k: int in f.items.size():
		var item: FishSwimObstacle = world.obstacles.get_at(f.items[k])
		var can_pass: bool = f.item_pass[k] == 1
		var strength: float = weight(p, item, can_pass, pos.y)
		if strength <= 0.0:
			continue
		var distance: float = item.plan_distance(plan)
		if distance >= radius + reach:
			continue
		var normal: Vector2 = item.outward(plan)
		var fade: float = clampf(1.0 - (distance - radius) / reach, 0.0, 1.5)
		if is_deep(f, item, plan, can_pass):
			# Pressed in: only the push off it (it keeps a gap pocket centred while the fish leaves).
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
				* clampf(1.0 - (distance - radius) / (reach * 0.5), 0.0, 1.5)
			)
		pushes += push * weight_here
		if not corner and not f.gap_hold:
			var side: float = around_side(
				f, item, goal, normal, world.obstacles.shape_centre(f.items[k])
			)
			var tangent: Vector2 = Vector2(-normal.y, normal.x) * side
			pushes += tangent * (t.item_around_weight * strength * minf(fade, 1.0))
		if can_pass:
			climb += t.item_climb_weight * strength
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
	if f.gap_hold:
		pushes += _hold_pull(f, plan, goal, radius)
	flat += pushes
	return Vector3(flat.x, want.y + climb, flat.y)


## While the way to the goal is open but too narrow (a closed gap on the line to the goal) the fish
## keeps to the line it came along: a sideways pull toward it, up to item_hold_weight, so it circles
## in front of the gap instead of going round the items next to it.
func _hold_pull(f: FishSwimMember, plan: Vector2, goal: Vector3, radius: float) -> Vector2:
	var line: Vector2 = Vector2(goal.x, goal.z) - f.hold_from
	if line.length_squared() < 1.0e-12:
		return Vector2.ZERO
	var along: Vector2 = line.normalized()
	var off: Vector2 = plan - f.hold_from
	var side: Vector2 = off - along * off.dot(along)
	var lateral: float = side.length()
	if lateral < 1.0e-9:
		return Vector2.ZERO
	return -side / lateral * (_tuning.item_hold_weight * minf(lateral / radius, 1.0))


## The side (+1 or -1 of the tangent of the outward normal) a fish goes round an item by: the side
## of the goal seen from the centre of the shape the item belongs to (touching items are one shape),
## on the line to the goal the way of the middle of the tank, else +1; kept for item_around_hold_s.
func around_side(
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
	if f.goal_blocked:
		reach *= _tuning.item_creep_zone_factor
	var plan: Vector2 = Vector2(pos.x, pos.z)
	var cap: float = INF
	for k: int in f.items.size():
		var item: FishSwimObstacle = world.obstacles.get_at(f.items[k])
		var can_pass: bool = f.item_pass[k] == 1
		if weight(p, item, can_pass, pos.y) <= 0.0 or is_deep(f, item, plan, can_pass):
			continue
		var share: float = clampf((item.plan_distance(plan) - p.item_radius_m) / reach, 0.0, 1.0)
		cap = minf(cap, p.top_speed_m_s * lerpf(_tuning.item_creep_fraction, 1.0, share))
	return cap


## The free distance ahead along a horizontal direction before the footprints (grown by the gated
## radius) of the near items stop the fish; INF when nothing is in the way.
func free_ahead(
	world: FishSwimWorld, f: FishSwimMember, from: Vector3, dx: float, dz: float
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
		if weight(p, item, can_pass, from.y) <= 0.0:
			continue
		if is_deep(f, item, plan, can_pass):
			# On its way out of the clearance: only the box itself stops the fish.
			var margin: float = _tuning.item_tight_margin_m
			best = minf(best, item.brake_distance(plan, dir, 2.0 * margin, margin))
			continue
		best = minf(best, item.brake_distance(plan, dir, gate, tolerance))
	return best


## True when a target is free of the items (above a low one it is lifted to its clearance height)
## and the fish sees it (the straight way does not cross a grown footprint); the accepted target is
## in checked.
func target_ok(world: FishSwimWorld, f: FishSwimMember, target: Vector3) -> bool:
	var p: FishSwimParams = f.params
	var obstacles: FishSwimObstacles = world.obstacles
	var lifted: Vector3 = target
	for _lift: int in obstacles.size():
		var blocked: int = obstacles.blocking(lifted, p.item_radius_m, p.item_radius_v_m)
		if blocked < 0:
			break
		lifted.y = obstacles.get_at(blocked).top_m + p.item_radius_v_m
		FishSwimLimits.vertical(world, p, lifted.x, lifted.z, _scratch)
		if lifted.y > _scratch.max_y:
			return false
	if obstacles.blocking(lifted, p.item_radius_m, p.item_radius_v_m) >= 0:
		return false
	var gate: float = p.item_radius_m * _tuning.item_gate_ratio
	var tolerance: float = p.item_radius_m * _tuning.item_escape_depth_ratio
	if obstacles.segment_blocked(f.position, lifted, gate, p.item_radius_v_m, tolerance):
		return false
	checked = lifted
	return true


## The hop of an overridden fish round its goal, or when that is not free and in sight (and neither
## are a few random hops) the fallback point away from the items that hold the fish.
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


## A point a little way off the items that hold the fish, along their mean outward normal (back
## along the heading when they cancel), made free: the target when no draw was free and in sight.
func fallback(world: FishSwimWorld, f: FishSwimMember, first: Vector3) -> Vector3:
	var p: FishSwimParams = f.params
	# A fish that is itself inside the grown footprint of an item goes to the nearest free point.
	var here: Vector3 = FishSwimLimits.nearest_valid(
		world, p, f.position, _tuning.wall_margin_m, _tuning.band_inset_m, _scratch, _tuning, true
	)
	if here.distance_to(f.position) > 1.0e-5:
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
	var spot: Vector3 = f.position + Vector3(away.x, 0.0, away.y) * (reach + p.body_length_m)
	return FishSwimLimits.nearest_valid(
		world, p, spot, _tuning.wall_margin_m, _tuning.band_inset_m, _scratch, _tuning, true
	)


## A centre that stepped into a box is put back outside by the shortest way (the last resort; the
## steering keeps the fish out). A fish that already was inside is left alone: it is on its way out.
func push_out(
	world: FishSwimWorld, f: FishSwimMember, next: Vector3, v: FishSwimLimits.Vertical
) -> Vector3:
	var obstacles: FishSwimObstacles = world.obstacles
	var margin: float = _tuning.item_tight_margin_m
	for index: int in obstacles.size():
		var item: FishSwimObstacle = obstacles.get_at(index)
		if not item.contains(next) or item.contains(f.position):
			continue
		var local: Vector2 = item.to_local(Vector2(next.x, next.z))
		var gap_u: float = item.half_size.x - absf(local.x)
		var gap_v: float = item.half_size.y - absf(local.y)
		if item.top_m - next.y <= minf(gap_u, gap_v) and item.top_m + margin <= v.hard_high:
			next.y = item.top_m + margin
			continue
		if gap_u < gap_v:
			local.x = (1.0 if local.x >= 0.0 else -1.0) * (item.half_size.x + margin)
		else:
			local.y = (1.0 if local.y >= 0.0 else -1.0) * (item.half_size.y + margin)
		var plan: Vector2 = item.to_plan(local)
		next.x = clampf(plan.x, -f.hard.x, f.hard.x)
		next.z = clampf(plan.y, -f.hard.y, f.hard.y)
	return next
