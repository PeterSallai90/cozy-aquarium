class_name FishSwimLimits
extends RefCounted
## Where a fish may be (ADR 0015 rule 4), static and pure. Horizontally the hard limit is the glass
## minus the horizontal radius of the fish. Vertically it is FishZones: the hard limits (bed plus
## extent and clearance, water line minus extent) and the species band at (x, z), with the depth
## preference applied. Items are in FishSwimObstacles and FishSwimFree (#168).


## The vertical limits at one (x, z); filled by vertical() so the simulation can reuse one object.
## min_y and max_y are the zone band, hard_low and hard_high the hard limits (all the pinned height
## when the column is too small for the fish).
class Vertical:
	extends FishZones.OriginRange

	## The preferred height: band centre plus the fraction of the band height, kept in the band.
	func preferred(fraction: float) -> float:
		return clampf(min_y + (max_y - min_y) * (0.5 + fraction), min_y, max_y)


## The largest |x| (or |z|) of the origin inside a glass span of `size_m`.
static func half_extent(size_m: float, radius_m: float) -> float:
	return maxf(size_m / 2.0 - radius_m, 0.0)


static func vertical(
	world: FishSwimWorld, params: FishSwimParams, x: float, z: float, out: Vertical
) -> void:
	FishZones.fill_range(
		out,
		params.zone,
		world.surface_at.call(x, z),
		world.water_line_m,
		world.grain_allowance_m,
		params.extents
	)


## True when the origin is outside the hard limits, or more than `margin_m` (plus `tolerance_m`)
## outside the band.
static func is_outside(
	world: FishSwimWorld,
	params: FishSwimParams,
	at: Vector3,
	margin_m: float,
	tolerance_m: float,
	scratch: Vertical
) -> bool:
	var radius: float = params.extents.horizontal_radius_m
	var half_x: float = half_extent(world.interior_size_m.x, radius)
	var half_z: float = half_extent(world.interior_size_m.z, radius)
	if absf(at.x) > half_x + tolerance_m or absf(at.z) > half_z + tolerance_m:
		return true
	vertical(world, params, at.x, at.z, scratch)
	if at.y < scratch.hard_low - tolerance_m or at.y > scratch.hard_high + tolerance_m:
		return true
	return (
		at.y < scratch.min_y - margin_m - tolerance_m
		or at.y > scratch.max_y + margin_m + tolerance_m
	)


## The nearest point that is valid for a fish: x and z clamped to the glass limits shrunk by
## `wall_margin_m`, the height moved into the band (shrunk by `inset_m`) at that (x, z). With
## items in the world the point is also free of them (FishSwimFree, ADR 0016 rule 5): not inside
## any box, and with `clear` also outside every grown footprint it cannot pass over; the straight
## path to it crosses no box except the ones that contain `at`. `tuning` null ignores the items; of
## equally near points the one nearest `prefer` wins.
static func nearest_valid(
	world: FishSwimWorld,
	params: FishSwimParams,
	at: Vector3,
	wall_margin_m: float,
	inset_m: float,
	scratch: Vertical,
	tuning: FishSwimTuning = null,
	clear: bool = false,
	prefer: Vector3 = Vector3.INF
) -> Vector3:
	var base: Vector3 = clamp_to_limits(world, params, at, wall_margin_m, inset_m, scratch)
	if tuning == null or world.obstacles.is_empty():
		return base
	return FishSwimFree.nearest(world, params, tuning, at, base, scratch, clear, prefer)


## The glass and band clamp of `at` (what nearest_valid returns without items).
static func clamp_to_limits(
	world: FishSwimWorld,
	params: FishSwimParams,
	at: Vector3,
	wall_margin_m: float,
	inset_m: float,
	scratch: Vertical
) -> Vector3:
	var radius: float = params.extents.horizontal_radius_m
	var half_x: float = maxf(half_extent(world.interior_size_m.x, radius) - wall_margin_m, 0.0)
	var half_z: float = maxf(half_extent(world.interior_size_m.z, radius) - wall_margin_m, 0.0)
	var x: float = clampf(at.x, -half_x, half_x)
	var z: float = clampf(at.z, -half_z, half_z)
	vertical(world, params, x, z, scratch)
	var low: float = scratch.min_y
	var high: float = scratch.max_y
	if high - low > 2.0 * inset_m:
		low += inset_m
		high -= inset_m
	return Vector3(x, clampf(at.y, low, high), z)


## The glass ahead of a fish: x is the distance to travel before it must stop (INF when nothing is
## ahead), y and z the horizontal direction of travel. A fish flush with the glass whose heading
## points only slightly into it glides along the glass: that part of its motion is dropped instead
## of the fish being held still by the sign of a rounding error.
static func glass_brake(
	from: Vector3, dx: float, dz: float, limit: Vector2, slack: float, glide: float
) -> Vector3:
	var best: float = INF
	if dx > 1.0e-6:
		var gap_x: float = limit.x - from.x
		if gap_x <= 0.0 and dx <= glide:
			dx = 0.0
		else:
			best = (gap_x + slack) / dx
	elif dx < -1.0e-6:
		var gap_x: float = limit.x + from.x
		if gap_x <= 0.0 and dx >= -glide:
			dx = 0.0
		else:
			best = (gap_x + slack) / -dx
	if dz > 1.0e-6:
		var gap_z: float = limit.y - from.z
		if gap_z <= 0.0 and dz <= glide:
			dz = 0.0
		else:
			best = minf(best, (gap_z + slack) / dz)
	elif dz < -1.0e-6:
		var gap_z: float = limit.y + from.z
		if gap_z <= 0.0 and dz >= -glide:
			dz = 0.0
		else:
			best = minf(best, (gap_z + slack) / -dz)
	return Vector3(best, dx, dz)


## The glass-avoid terms of a wish: within `avoid` of a soft glass limit nothing pulls the fish into
## it and it steers away (weight `weight`).
static func steer_from_glass(
	want: Vector3, pos: Vector3, half: Vector2, avoid: float, weight: float
) -> Vector3:
	var near_x: float = pos.x - half.x + avoid
	var near_z: float = pos.z - half.y + avoid
	if near_x > 0.0:
		want.x = minf(want.x, 0.0) - minf(near_x / avoid, 1.5) * weight
	elif pos.x + half.x - avoid < 0.0:
		want.x = maxf(want.x, 0.0) + minf((avoid - half.x - pos.x) / avoid, 1.5) * weight
	if near_z > 0.0:
		want.z = minf(want.z, 0.0) - minf(near_z / avoid, 1.5) * weight
	elif pos.z + half.y - avoid < 0.0:
		want.z = maxf(want.z, 0.0) + minf((avoid - half.y - pos.z) / avoid, 1.5) * weight
	return want


## The distance along a horizontal direction to the glass limits (`half` is the soft box).
static func free_along(from: Vector3, dx: float, dz: float, half: Vector2, slack: float) -> float:
	var best: float = INF
	if dx > 1.0e-6:
		best = (half.x - from.x + slack) / dx
	elif dx < -1.0e-6:
		best = (-half.x - from.x - slack) / dx
	if dz > 1.0e-6:
		best = minf(best, (half.y - from.z + slack) / dz)
	elif dz < -1.0e-6:
		best = minf(best, (-half.y - from.z - slack) / dz)
	return best


## The part of a wish that points into the glass fades out near it: the fish slides along it.
static func fade_at_glass(want: Vector3, pos: Vector3, half: Vector2, zone: float) -> Vector3:
	if want.x > 0.0:
		want.x *= clampf((half.x - pos.x) / zone, 0.0, 1.0)
	elif want.x < 0.0:
		want.x *= clampf((half.x + pos.x) / zone, 0.0, 1.0)
	if want.z > 0.0:
		want.z *= clampf((half.y - pos.z) / zone, 0.0, 1.0)
	elif want.z < 0.0:
		want.z *= clampf((half.y + pos.z) / zone, 0.0, 1.0)
	return want
