extends RefCounted
## The seeded scenes of the pass-over checks of #168 (ADR 0016 Amendment 2), each simulated once per
## suite and cached in a static: fish wandering among catalog items in a catalog tank (corydoras at
## river stones in the large tank, angelfish at clay amphoras in tank_medium_1) and the tetra that
## is sent over the river stone. Every scene has a no-item control (same fish, uids and seeds, no
## item). A scene records the smoothness checker of #35 (with the pitch rate cap), the vertical
## checks, the hard limits, the clip and inside counts against the independent Box oracle and the
## depth samples. Test helper only.

const Api := preload("res://tests/helpers/fish_swim_api.gd")
const FishApi := preload("res://tests/helpers/fish_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")
const Checks := preload("res://tests/helpers/fish_item_checks.gd")
const Factory := preload("res://tests/helpers/factory.gd")

const MEDIUM: StringName = &"tank_medium_1"
const SETTLE_S: float = 30.0
const DEPTH_EVERY: int = 6
const CORY_COUNT: int = 6
const GAP_FACTOR: float = 0.8
const CORY_RUN_S: float = 120.0
const ANGEL_RUN_S: float = 150.0
const PASS_START_X: float = -0.2
const PASS_TARGET_X: float = 0.2
const PASS_RUN_S: float = 30.0
const BAND_LOW: float = 0.3
const BAND_HIGH: float = 0.7

static var _cache: Dictionary = {}


## The river stones of the corydoras scene (x, z): scale 1, no rotation, no two touching.
static func stone_spots() -> Array[Vector2]:
	return [
		Vector2(-0.30, 0.05),
		Vector2(-0.15, -0.05),
		Vector2(0.0, 0.05),
		Vector2(0.15, -0.05),
		Vector2(0.30, 0.05),
	]


static func _items(id: StringName, spots: Array[Vector2]) -> Array[PlacedItem]:
	var result: Array[PlacedItem] = []
	var uids: Array[String] = Rig.uids(spots.size(), 909)
	for index: int in spots.size():
		result.append(
			Factory.item(uids[index], id, Vector3(spots[index].x, 0.0, spots[index].y), 0.0, 1.0)
		)
	return result


## The corydoras scene (with or without the stones), 1/60 s.
static func cory(with_items: bool) -> Dictionary:
	var key: String = "cory/%s" % with_items
	if not _cache.has(key):
		var items: Array[PlacedItem] = []
		if with_items:
			items = _items(ItemRig.STONE, stone_spots())
		_cache[key] = scene(Rig.LARGE, FishApi.CORY, CORY_COUNT, items, CORY_RUN_S, Rig.STEP)
	return _cache[key]


## The angelfish scene of the review (round 3, major finding 2): one angelfish in tank_medium_1 from
## x = -0.2, z = 0 at half its band, facing +x, steering seed 777, and two clay amphoras at x = 0
## with a gap of 0.8 x the gap the fish needs between them (a closed gap: round or over).
## 30 s settle, then 120 s of depth samples. With the amphoras but without the pass-over fix the
## fish ends up hovering at the band top (mean 0.227 m, band top 0.233 m) against a no-item control
## mean of 0.188 m.
static func angel(with_items: bool) -> Dictionary:
	var key: String = "angel/%s" % with_items
	if not _cache.has(key):
		_cache[key] = _angel(with_items)
	return _cache[key]


static func _angel(with_items: bool) -> Dictionary:
	var setup: Rig.Setup = ItemRig.open_one(FishApi.ANGEL, -0.2, 0.0, 0.5, MEDIUM)
	if setup == null or not ItemApi.available():
		return {"ok": false}
	var items: Array[PlacedItem] = []
	if with_items:
		var member: Rig.Member = setup.members[0]
		var definition: ItemDefinition = ItemRig.catalog().get_definition(ItemRig.AMPHORA)
		var offset: float = (
			ItemRig.need(member) * GAP_FACTOR / 2.0 + definition.footprint_cm.z / 200.0
		)
		items = [
			Factory.item("d3000000", ItemRig.AMPHORA, Vector3(0.0, 0.0, -offset), 0.0, 1.0),
			Factory.item("d3000001", ItemRig.AMPHORA, Vector3(0.0, 0.0, offset), 0.0, 1.0),
		]
	return scene_of(setup, items, ANGEL_RUN_S, Rig.STEP)


## The neon tetra sent from x = -0.2 to x = 0.2 over the river stone at the origin (the pass-over
## run of test_fish_items_avoid.gd) or, as the control, along the same line with no item.
static func tetra(step: float, with_stone: bool) -> Dictionary:
	var key: String = "tetra/%d/%s" % [roundi(1.0 / step), with_stone]
	if not _cache.has(key):
		_cache[key] = _tetra(step, with_stone)
	return _cache[key]


static func _tetra(step: float, with_stone: bool) -> Dictionary:
	var draw: RandomNumberGenerator = RandomNumberGenerator.new()
	draw.seed = Rig.SIM_SEED
	var start_fraction: float = lerpf(BAND_LOW, BAND_HIGH, draw.randf())
	var end_fraction: float = lerpf(BAND_LOW, BAND_HIGH, draw.randf())
	var setup: Rig.Setup = ItemRig.open_one(FishApi.NEON, PASS_START_X, 0.0, start_fraction)
	if setup == null or not ItemApi.available():
		return {"ok": false}
	var member: Rig.Member = setup.members[0]
	var boxes: Array[ItemRig.Box] = []
	if with_stone:
		var stone: PlacedItem = Factory.item("b2000001", ItemRig.STONE, Vector3.ZERO, 0.0, 1.0)
		boxes.append(ItemRig.item_box(stone, setup.surface))
		var definition: ItemDefinition = ItemRig.catalog().get_definition(ItemRig.STONE)
		var obstacle: Object = ItemApi.from_item(
			stone, definition, float(setup.surface.call(0.0, 0.0))
		)
		ItemApi.set_obstacles(setup.sim, ItemApi.set_of([obstacle]))
	var target: Vector3 = Vector3(
		PASS_TARGET_X, ItemRig.height_in_band(setup, member, PASS_TARGET_X, 0.0, end_fraction), 0.0
	)
	var track: ItemRig.Track = ItemRig.follow(setup, target, PASS_RUN_S, step)
	return {"ok": true, "track": track, "boxes": boxes, "setup": setup}


## The tetra low in its band, one body length from the grown footprint of a box it may pass over
## in principle (top + vertical radius under the band top) but cannot climb to in the room it has:
## the box top is 0.7 of the band height above the band bottom less the vertical radius. The fish
## is sent along x = -0.2 .. 0.2 through the box at the origin. The box is a test box, built from
## the stone footprint.
static func too_close(step: float) -> Dictionary:
	var key: String = "close/%d" % roundi(1.0 / step)
	if not _cache.has(key):
		_cache[key] = _too_close(step)
	return _cache[key]


static func _too_close(step: float) -> Dictionary:
	var probe: Rig.Setup = ItemRig.open_one(FishApi.NEON, 0.0, 0.0, 0.0)
	if probe == null or not ItemApi.available():
		return {"ok": false}
	var member: Rig.Member = probe.members[0]
	var low: float = ItemRig.band_low(probe, member, 0.0, 0.0)
	var high: float = ItemRig.band_top(probe, member, 0.0, 0.0)
	var top: float = low + 0.7 * (high - low) - ItemRig.radius_v(member)
	var size: Vector3 = ItemRig.footprint_cm(ItemRig.STONE)
	var box: ItemRig.Box = ItemRig.Box.new(
		"b3000001", Vector2.ZERO, Vector2(size.x / 200.0, size.z / 200.0), 0.0, top
	)
	var gate: float = (
		ItemRig.radius_h(member) * ItemApi.tuning_number(Api.tuning(), "item_gate_ratio")
	)
	var start_x: float = -(box.half.x + gate + member.length_m)
	var setup: Rig.Setup = ItemRig.open_one(FishApi.NEON, start_x, 0.0, 0.0)
	var boxes: Array[ItemRig.Box] = [box]
	ItemRig.apply(setup, boxes)
	var target: Vector3 = Vector3(-start_x, ItemRig.height_in_band(setup, member, 0.0, 0.0), 0.0)
	var track: ItemRig.Track = ItemRig.follow(setup, target, PASS_RUN_S, step)
	return {"ok": true, "track": track, "box": box, "setup": setup, "start_x": start_x}


## A scene: `count` fish of `id` wandering for `seconds` in tank `tank_id` among `items` (none: the
## control). The measures are in the returned dictionary.
static func scene(
	tank_id: StringName,
	id: StringName,
	count: int,
	items: Array[PlacedItem],
	seconds: float,
	step: float
) -> Dictionary:
	var setup: Rig.Setup = Rig.open(tank_id, Rig.crowd(id, count))
	if setup == null or not ItemApi.available():
		return {"ok": false}
	return scene_of(setup, items, seconds, step)


## The same for a setup that is already built.
static func scene_of(
	setup: Rig.Setup, items: Array[PlacedItem], seconds: float, step: float
) -> Dictionary:
	var boxes: Array[ItemRig.Box] = ItemRig.item_boxes(items, setup.surface)
	if not items.is_empty():
		var made: Object = ItemApi.from_items(items, ItemRig.catalog(), setup.surface)
		ItemApi.set_obstacles(setup.sim, made)
	var obs: Rig.Observer = Rig.Observer.new(setup)
	var smooth: Rig.Smooth = Rig.Smooth.new(setup.members)
	var vertical: Checks.Vertical = Checks.Vertical.new(setup.members)
	var limits: Rig.Limits = Rig.Limits.new(setup)
	var heights: PackedFloat64Array = PackedFloat64Array()
	var near_top: int = 0
	var inside: int = 0
	var clipped: int = 0
	var margin: float = ItemApi.tuning_number(Api.tuning(), "band_margin_m")
	var settle: int = roundi(SETTLE_S / step)
	for index: int in roundi(seconds / step):
		setup.sim.call("step", step)
		obs.read()
		var time: float = (index + 1) * step
		smooth.check(obs, time, step)
		vertical.check(obs, time, step)
		limits.check(obs, time, false)
		for fish: int in setup.members.size():
			var at: Vector3 = obs.position[fish]
			var member: Rig.Member = setup.members[fish]
			if obs.recovering[fish] == 0:
				for box: ItemRig.Box in boxes:
					if box.inside(at):
						inside += 1
					if box.plan_inside(at.x, at.z):
						if at.y - box.top < ItemRig.CLEARANCE_FRACTION * ItemRig.radius_v(member):
							clipped += 1
			if index >= settle and index % DEPTH_EVERY == 0:
				heights.append(at.y)
				if at.y >= ItemRig.band_top(setup, member, at.x, at.z) - margin:
					near_top += 1
	return {
		"ok": true,
		"setup": setup,
		"smooth": smooth,
		"vertical": vertical,
		"limits": limits,
		"inside": inside,
		"clipped": clipped,
		"heights": heights,
		"near_top": near_top,
		"boxes": boxes,
	}


static func mean(values: PackedFloat64Array) -> float:
	return Rig.mean(values)


static func deviation(values: PackedFloat64Array) -> float:
	var centre: float = Rig.mean(values)
	var sum: float = 0.0
	for value: float in values:
		sum += (value - centre) * (value - centre)
	return sqrt(sum / maxf(values.size(), 1.0))
