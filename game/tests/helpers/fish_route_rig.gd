extends RefCounted
## The fixtures of the route tests of #168 (ADR 0016 Amendment 4): FishSwimRoute.plan(world, params,
## tuning, mask, from, to, out) -> bool, late-bound because the class does not exist before the
## implementation (a direct reference would be a parse error that aborts the whole run), plus an
## independent oracle for "this leg is clear of the grown footprints" written from the ADR, so the
## production geometry is never the only judge. The boxes are the test-only water-line boxes of the
## BA decisions (they reach above every band, so no species may pass over them). Test helper only.

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const FishApi := preload("res://tests/helpers/fish_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")

const ROUTE_PATH := "res://systems/fish/fish_swim_route.gd"
## Tolerance of the geometry (metres).
const EPS: float = 1.0e-6
## Samples along a leg for the clearance oracle.
const LEG_SAMPLES: int = 400


## One world, one fish and the obstacle set of the boxes.
class Fixture:
	extends RefCounted
	var setup: Rig.Setup = null
	var member: Rig.Member = null
	var world: FishSwimWorld = null
	var params: FishSwimParams = null
	var tuning: FishSwimTuning = null
	var boxes: Array[ItemRig.Box] = []
	var mask: PackedByteArray = PackedByteArray()
	## The radius the route keeps from a footprint before the margin: item radius x gate ratio.
	var gate: float = 0.0
	## The soft glass limits of the fish centre in the plan (x and z).
	var glass: Vector2 = Vector2.ZERO

	## The number of boxes of the set that this species may swim over.
	func passable_count() -> int:
		var count: int = 0
		for flag: int in mask:
			count += flag
		return count


## The result of one call.
class Planned:
	extends RefCounted
	var found: bool = false
	var from: Vector2 = Vector2.ZERO
	var to: Vector2 = Vector2.ZERO
	## What the planner wrote into `out`, as it is.
	var raw: PackedVector2Array = PackedVector2Array()

	## The waypoints without the goal: the architect lists "goal in sight: empty route" while the
	## decision says "with `to` last", so a trailing goal is dropped and the rest are the corners.
	func corners() -> PackedVector2Array:
		var result: PackedVector2Array = raw.duplicate()
		if not result.is_empty() and result[result.size() - 1].distance_to(to) < EPS:
			result.remove_at(result.size() - 1)
		return result

	## from, the corners and the goal.
	func path() -> PackedVector2Array:
		var result: PackedVector2Array = PackedVector2Array([from])
		result.append_array(corners())
		result.append(to)
		return result

	func length() -> float:
		var points: PackedVector2Array = path()
		var total: float = 0.0
		for index: int in range(1, points.size()):
			total += points[index - 1].distance_to(points[index])
		return total


static func available() -> bool:
	return ItemApi.declares(ROUTE_PATH, "plan")


static func missing_message() -> String:
	return "FishSwimRoute.plan is missing (ADR 0016 Amendment 4)"


## A fixture in the large tank (or `tank_id`) with one fish of `id` and `boxes` as the obstacles;
## null while a steering class is missing.
static func fixture(
	id: StringName, boxes: Array[ItemRig.Box], tank_id: StringName = Rig.LARGE
) -> Fixture:
	var setup: Rig.Setup = Rig.open(tank_id, [Rig.entry(id, Rig.uids(1)[0])])
	if setup == null or not ItemApi.available():
		return null
	var fix: Fixture = Fixture.new()
	fix.setup = setup
	fix.member = setup.members[0]
	fix.world = setup.world as FishSwimWorld
	fix.params = fix.member.params as FishSwimParams
	fix.tuning = Api.tuning() as FishSwimTuning
	fix.boxes = boxes
	if not boxes.is_empty():
		fix.world.set("obstacles", ItemRig.obstacle_set(boxes))
	fix.mask = FishSwimItems.new(fix.tuning).passable_mask(fix.world, fix.params)
	fix.gate = ItemRig.radius_h(fix.member) * ItemApi.tuning_number(fix.tuning, "item_gate_ratio")
	var margin: float = ItemApi.tuning_number(fix.tuning, "wall_margin_m")
	var body: float = float(fix.member.extents.get("horizontal_radius_m"))
	fix.glass = Vector2(
		maxf(setup.interior.x / 2.0 - body - margin, 0.0),
		maxf(setup.interior.z / 2.0 - body - margin, 0.0)
	)
	return fix


## FishSwimRoute.plan on a fixture. `tuning` replaces the shipped one when given.
static func plan(
	fix: Fixture, from: Vector2, to: Vector2, tuning: FishSwimTuning = null
) -> Planned:
	var made: Planned = Planned.new()
	made.from = from
	made.to = to
	var script: GDScript = ItemApi.script_of(ROUTE_PATH)
	if script == null:
		return made
	var out: PackedVector2Array = PackedVector2Array()
	var used: FishSwimTuning = fix.tuning if tuning == null else tuning
	made.found = bool(script.call("plan", fix.world, fix.params, used, fix.mask, from, to, out))
	made.raw = out
	return made


## A water-line slab between two corners (the walls of the pockets).
static func slab(fix_setup: Rig.Setup, uid: String, low: Vector2, high: Vector2) -> ItemRig.Box:
	return ItemRig.slab(uid, low, high, fix_setup.water_line)


## True when the plan point lies strictly inside the footprint of `box` grown by `radius` on every
## side (the grown rectangle of the ADR, square corners), with the tolerance EPS.
static func inside_grown(box: ItemRig.Box, point: Vector2, radius: float) -> bool:
	var dx: float = point.x - box.centre.x
	var dz: float = point.y - box.centre.y
	var along_u: float = absf(dx * cos(box.angle) - dz * sin(box.angle))
	var along_v: float = absf(dx * sin(box.angle) + dz * cos(box.angle))
	return along_u < box.half.x + radius - EPS and along_v < box.half.y + radius - EPS


## Empty when the straight leg a-b crosses no footprint grown by the gate radius of a box the
## species may not pass over, else a message with the first sample inside.
static func leg_problem(fix: Fixture, a: Vector2, b: Vector2) -> String:
	for step: int in LEG_SAMPLES + 1:
		var point: Vector2 = a.lerp(b, float(step) / LEG_SAMPLES)
		for index: int in fix.boxes.size():
			if index < fix.mask.size() and fix.mask[index] == 1:
				continue
			if inside_grown(fix.boxes[index], point, fix.gate):
				return (
					"leg %s -> %s enters the grown footprint of %s at %s"
					% [a, b, fix.boxes[index].uid, point]
				)
	return ""


## Empty when every leg of the route is clear (see leg_problem).
static func route_problem(fix: Fixture, made: Planned) -> String:
	var points: PackedVector2Array = made.path()
	for index: int in range(1, points.size()):
		var problem: String = leg_problem(fix, points[index - 1], points[index])
		if problem != "":
			return problem
	return ""


## Empty when every waypoint lies inside the soft glass limits.
static func glass_problem(fix: Fixture, made: Planned) -> String:
	for point: Vector2 in made.corners():
		if absf(point.x) > fix.glass.x + EPS or absf(point.y) > fix.glass.y + EPS:
			return "waypoint %s lies outside the glass limits %s" % [point, fix.glass]
	return ""
