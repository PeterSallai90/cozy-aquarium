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
var _gap_push: Vector2 = Vector2.ZERO
var _scratch: FishSwimLimits.Vertical = FishSwimLimits.Vertical.new()
var _masks: Dictionary[StringName, PackedByteArray] = {}
var _clears: Dictionary[StringName, PackedFloat64Array] = {}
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
	if world == null or world.obstacles.is_empty():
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
	var mask: PackedByteArray = passable_mask(world, p)
	for index: int in obstacles.size():
		var item: FishSwimObstacle = obstacles.get_at(index)
		if item.plan_distance(plan) > reach:
			continue
		var can_pass: bool = mask[index] == 1
		f.items.append(index)
		f.item_pass.append(1 if can_pass else 0)
		if (
			not can_pass
			and pos.y < item.top_m + p.item_radius_v_m
			and item.grown_depth(plan, gate) > tolerance
		):
			f.escaping = true
	if not f.items.is_empty():
		var aim: Vector3 = f.target
		if f.has_override and f.detour_left <= 0.0:
			aim = f.override_goal
		f.goal_blocked = obstacles.segment_blocked(
			pos, aim, gate, p.item_radius_v_m, tolerance, passable_mask(world, p)
		)
	if not f.escaping:
		return
	if (
		f.escape_from.is_finite()
		and pos.distance_to(f.escape_from) < p.item_radius_m * t.item_escape_refresh_ratio
	):
		return
	var goal: Vector3 = FishSwimLimits.nearest_valid(
		world, p, pos, t.wall_margin_m, t.band_inset_m, _scratch, t, true
	)
	if goal.distance_to(pos) < 1.0e-5:
		f.escaping = false
		f.escape_from = Vector3.INF
		return
	f.escape_goal = goal
	f.escape_from = pos


## 1 for every item of the world the fish may swim over (top + r_v at or below the band top at
## the item), 0 for the others. Computed once per species
## for a world and its obstacle set (a new world or set starts again).
func passable_mask(world: FishSwimWorld, p: FishSwimParams) -> PackedByteArray:
	if world != _mask_world or world.obstacles != _mask_obstacles:
		_masks.clear()
		_clears.clear()
		_mask_world = world
		_mask_obstacles = world.obstacles
	if _masks.has(p.species_key):
		return _masks[p.species_key]
	var mask: PackedByteArray = PackedByteArray()
	var clears: PackedFloat64Array = PackedFloat64Array()
	for index: int in world.obstacles.size():
		var item: FishSwimObstacle = world.obstacles.get_at(index)
		var top: float = _band_top(world, p, item)
		var need: float = item.top_m + p.item_radius_v_m
		mask.append(1 if need <= top else 0)
		# The crossing height: the line plus a share of the vertical radius as a dip allowance, never
		# above what the top of the band leaves reachable (at least the line for a passable item).
		clears.append(minf(need + p.item_radius_v_m * _tuning.item_cross_slack, top))
	_masks[p.species_key] = mask
	_clears[p.species_key] = clears
	return mask


## The crossing height c of item `index` (see passable_mask): what the climb aims at.
func clearance(world: FishSwimWorld, p: FishSwimParams, index: int) -> float:
	passable_mask(world, p)
	return _clears[p.species_key][index]


## The top of the band of the fish at the item.
func _band_top(world: FishSwimWorld, p: FishSwimParams, item: FishSwimObstacle) -> float:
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
	return _scratch.max_y


## True when item `k` of the near list is an obstacle for the fish at height `y`: always for an
## item it cannot pass over, for a low one while the fish is below top + r_v and not committed.
func is_obstacle(world: FishSwimWorld, f: FishSwimMember, k: int, y: float) -> bool:
	if f.item_pass[k] != 1:
		return true
	var item: FishSwimObstacle = world.obstacles.get_at(f.items[k])
	if f.cross_until.has(item.uid):
		return false
	return y < item.top_m + f.params.item_radius_v_m


## The run of a fish to the footprint of an item grown by `gate`, along its heading: x is the
## distance (0 inside; when the heading misses, the plan distance to the grown footprint), y is 1
## when the heading hits it, else 0.
func _run(item: FishSwimObstacle, plan: Vector2, heading: Vector2, gate: float) -> Vector2:
	if item.inside_grown(plan, gate):
		return Vector2(0.0, 1.0)
	var span: Vector2 = item.line_span(plan, heading, gate)
	if span.x == INF:
		return Vector2(maxf(item.plan_distance(plan) - gate, 0.0), 0.0)
	return Vector2(maxf(span.x, 0.0), 1.0)


## The one decision per fish and low item (ADR 0016 Amendment 2 rule 2): commit to cross it when the
## fish is over it or on a heading from which it can climb to top + r_v before the grown edge, drop
## the commitment (a refusal for item_cross_hold_s) when even the full pitch limit no longer
## reaches that line, release it item_cross_hold_s after the fish left the grown footprint.
func update_crossing(world: FishSwimWorld, f: FishSwimMember, pos: Vector3) -> void:
	var p: FishSwimParams = f.params
	var t: FishSwimTuning = _tuning
	var gate: float = p.item_radius_m * t.item_gate_ratio
	var plan: Vector2 = Vector2(pos.x, pos.z)
	var heading: Vector2 = Vector2(sin(f.yaw), cos(f.yaw))
	var lag: float = f.speed * t.pitch_response_s
	var y_pred: float = pos.y + f.speed * sin(f.travel_pitch) * t.pitch_response_s
	var reach_y: float = maxf(f.speed * t.look_ahead_s, 2.0 * p.body_length_m)
	var overriding: bool = f.mode == FishSwimState.Mode.OVERRIDE and not f.escaping
	var room_high: float = f.vert.hard_high if overriding else f.ahead_high
	var near: PackedStringArray = PackedStringArray()
	for k: int in f.items.size():
		if f.item_pass[k] != 1:
			continue
		var item: FishSwimObstacle = world.obstacles.get_at(f.items[k])
		var uid: String = item.uid
		near.append(uid)
		var line: float = item.top_m + p.item_radius_v_m
		var run: Vector2 = _run(item, plan, heading, gate)
		var inside: bool = item.inside_grown(plan, gate)
		var room: float = atan2(maxf(room_high - line, 0.0), reach_y)
		if f.cross_until.has(uid) and not inside:
			var full: float = minf(p.pitch_limit, room)
			if not _able(y_pred, line, run.x, lag, full):
				f.cross_until.erase(uid)
				f.cross_refused_until[uid] = clock + t.item_cross_hold_s
		if f.cross_refused_until.get(uid, -1.0) <= clock:
			var planned: float = minf(t.item_cross_pitch_fraction * p.pitch_limit, room)
			var edge: float = item.plan_distance(plan)
			# The same distance feeds the commit and the abort check and the floor.
			# Over the footprint at or above its top the fish is committed. In the grown ring only when it
			# can still climb to the line before the footprint (else it is an obstacle and goes round).
			var over: bool = (
				inside
				and pos.y >= item.top_m
				and (edge <= 0.0 or _able(y_pred, line, edge, lag, planned))
			)
			var ahead: bool = false
			if run.y > 0.5 and _able(y_pred, line, run.x, lag, planned):
				var need: float = maxf(line - y_pred, 0.0)
				var horizon: float = p.item_radius_m + t.item_avoid_reach_bl * p.body_length_m + lag
				if need > 0.0 and tan(planned) > 1.0e-9:
					horizon += need / tan(planned)
					ahead = run.x <= horizon
				else:
					ahead = need <= 0.0 and run.x <= horizon
			if over or ahead:
				f.cross_until[uid] = clock + t.item_cross_hold_s
		if f.cross_until.has(uid) and clock > f.cross_until[uid] and not inside:
			f.cross_until.erase(uid)
	if f.cross_until.is_empty():
		return
	# A commitment to an item that left the near list is over once its hold time has run out.
	for uid: String in f.cross_until.keys():
		if clock > f.cross_until[uid] and not near.has(uid):
			f.cross_until.erase(uid)


## The wished pitch raised to the pitch floor of the items the fish crosses (cross_floor).
func apply_floor(world: FishSwimWorld, f: FishSwimMember, pos: Vector3, wanted: float) -> float:
	if f.cross_until.is_empty():
		return wanted
	return maxf(wanted, cross_floor(world, f, pos))


## True when a fish climbing at `angle` from the predicted height reaches `line` after the run.
func _able(y_pred: float, line: float, run: float, lag: float, angle: float) -> bool:
	return y_pred + tan(angle) * maxf(run - lag, 0.0) >= line


## The pitch (radians) a fish must at least have to reach the crossing height of the items it is
## committed to at the grown edge, and to hold it over them; -INF with no commitment.
func cross_floor(world: FishSwimWorld, f: FishSwimMember, pos: Vector3) -> float:
	var best: float = -INF
	if f.cross_until.is_empty():
		return best
	var p: FishSwimParams = f.params
	var gate: float = p.item_radius_m * _tuning.item_gate_ratio
	var plan: Vector2 = Vector2(pos.x, pos.z)
	var heading: Vector2 = Vector2(sin(f.yaw), cos(f.yaw))
	var lag: float = f.speed * _tuning.pitch_response_s
	var y_pred: float = pos.y + f.speed * sin(f.travel_pitch) * _tuning.pitch_response_s
	for k: int in f.items.size():
		if f.item_pass[k] != 1:
			continue
		var item: FishSwimObstacle = world.obstacles.get_at(f.items[k])
		if not f.cross_until.has(item.uid):
			continue
		var aim: float = clearance(world, p, f.items[k])
		var edge: float = item.plan_distance(plan)
		var holding: bool = y_pred >= aim or edge <= 0.0
		var length: float = _tuning.item_cross_run_bl * p.body_length_m
		if not holding:
			# Climbing: aim at the crossing height at the edge itself (d: the plan distance to the
			# box inside the grown ring, else the heading distance to the grown footprint).
			var d: float = (
				edge if item.inside_grown(plan, gate) else _run(item, plan, heading, gate).x
			)
			length = maxf(d - lag, 0.0)
		best = maxf(best, atan2(aim - y_pred, length))
	if best == -INF:
		return best
	return clampf(best, -p.pitch_limit, p.pitch_limit)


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
## into an item ahead removed and the go-around side. Vertically it changes nothing: the pitch floor
## of cross_floor lifts a fish that crosses.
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
				* clampf(
					1.0 - (distance - radius) / (reach * t.item_face_push_reach),
					0.0,
					t.item_push_cap
				)
			)
		pushes += push * weight_here
		if not corner or blocked:
			var side: float = around_side(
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
## footprints do not touch (their distance is more than twice the avoidance radius) with the middle
## of the gap ahead of the heading (or of the way to the goal). Neither holds, pushes or slows the
## fish; `_gap_push` is the sideways push toward the middle line between them (it centres an
## off-axis approach onto the gap).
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
	for a: int in count:
		if not is_obstacle(world, f, a, y):
			continue
		var first: FishSwimObstacle = world.obstacles.get_at(f.items[a])
		for b: int in range(a + 1, count):
			if not is_obstacle(world, f, b, y):
				continue
			var second: FishSwimObstacle = world.obstacles.get_at(f.items[b])
			var near_a: Vector2 = first.closest_point(second.centre)
			var near_b: Vector2 = second.closest_point(near_a)
			near_a = first.closest_point(near_b)
			var span: Vector2 = near_b - near_a
			var width: float = span.length()
			if width <= 2.0 * radius + 1.0e-4:
				continue
			var axis: Vector2 = span / width
			var middle: Vector2 = (near_a + near_b) * 0.5
			var way: Vector2 = heading
			if (middle - plan).dot(heading) <= 0.0 and to_goal.length_squared() > 1.0e-12:
				# Just through the gap (or turning): the way to the goal counts as well.
				way = to_goal.normalized()
			if (middle - plan).dot(way) <= 0.0 or absf(way.dot(axis)) > 0.8:
				continue
			if first.plan_distance(plan) > reach or second.plan_distance(plan) > reach:
				continue
			marks[a] = 1
			marks[b] = 1
			var offset: float = (middle - plan).dot(axis)
			_gap_push += (
				axis * (_tuning.item_around_weight * clampf(offset / (0.25 * radius), -1.0, 1.0))
			)
	return marks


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
		var in_gap: bool = k < f.gap_marks.size() and f.gap_marks[k] == 1
		if (
			not is_obstacle(world, f, k, pos.y)
			or in_gap
			or is_deep(f, item, plan, f.item_pass[k] == 1)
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
		2.0 * p.accel_max * maxf(free_ahead(world, f, pos, dir_x, dir_z), 0.0)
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
		if not is_obstacle(world, f, k, from.y) or (not skip.is_empty() and skip[k] == 1):
			continue
		if is_deep(f, item, plan, can_pass):
			# On its way out of the clearance: only the box itself stops the fish.
			var margin: float = _tuning.item_tight_margin_m
			best = minf(best, item.brake_distance(plan, dir, margin, 0.0))
			continue
		best = minf(best, item.brake_distance(plan, dir, gate, tolerance))
	return best


## True when a target is free of the items (above a low one it is lifted to its crossing height)
## and the fish sees it (the straight way does not cross a grown footprint); the accepted target is
## in checked.
func target_ok(world: FishSwimWorld, f: FishSwimMember, target: Vector3) -> bool:
	var p: FishSwimParams = f.params
	var obstacles: FishSwimObstacles = world.obstacles
	var lifted: Vector3 = target
	for _lift: int in obstacles.size():
		var blocked: int = obstacles.blocking(
			lifted, p.item_radius_m * _tuning.item_gate_ratio, p.item_radius_v_m
		)
		if blocked < 0:
			break
		if passable_mask(world, p)[blocked] != 1:
			return false
		lifted.y = clearance(world, p, blocked)
		FishSwimLimits.vertical(world, p, lifted.x, lifted.z, _scratch)
		if lifted.y > _scratch.max_y:
			return false
	if (
		obstacles.blocking(lifted, p.item_radius_m * _tuning.item_gate_ratio, p.item_radius_v_m)
		>= 0
	):
		return false
	var gate: float = p.item_radius_m * _tuning.item_gate_ratio
	var tolerance: float = p.item_radius_m * _tuning.item_escape_depth_ratio
	if obstacles.segment_blocked(
		f.position, lifted, gate, p.item_radius_v_m, tolerance, passable_mask(world, p)
	):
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
