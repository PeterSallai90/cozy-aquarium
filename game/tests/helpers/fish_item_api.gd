extends RefCounted
## Late-bound access to the #168 game classes (ADR 0016): FishSwimObstacle, FishSwimObstacles and
## the new members of FishSwimSim, FishView and FishSwimTuning. The tests were written before those
## classes exist, and a direct reference to a missing class is a parse error that aborts the whole
## run; going through load() keeps every other suite running and each test fails on its own with a
## readable message.
##
## The API the tests rely on is the one of the technical plan of #168 (sections 1, 2, 3 and 5):
## - FishSwimObstacle.create(uid, centre, half_size, angle, top_m) with the fields uid, centre
##   (x, z), half_size, angle and top_m, from_item(item, definition, surface_m), contains(point),
##   same_shape(other).
## - FishSwimObstacles.create(list), from_items(items, catalog, surface_at), size(), get_at(i),
##   is_empty(), same_shape(other), containing(point), crossings(from, to, skip).
## - FishSwimWorld.obstacles (never null), FishSwimSim.set_obstacles(obstacles),
##   FishSwimState.recovery_target.
## - FishView.get_obstacles() and FishView.is_recovering(uid).
## - FishSwimTuning item_radius_ratio, item_vertical_radius_ratio and
##   item_vertical_radius_ratio_by_species (and the other new values of the plan).

const OBSTACLE_PATH := "res://systems/fish/fish_swim_obstacle.gd"
const OBSTACLES_PATH := "res://systems/fish/fish_swim_obstacles.gd"
const PLACEMENT_PATH := "res://model/placement_rules.gd"
const WORLD_PATH := "res://systems/fish/fish_swim_world.gd"
const SIM_PATH := "res://systems/fish/fish_swim_sim.gd"
const STATE_PATH := "res://systems/fish/fish_swim_state.gd"
const VIEW_PATH := "res://scenes/tank/fish/fish_view.gd"
const MISSING_NUMBER := -999.0
## The new FishSwimTuning properties of the plan (section 3) and their defaults.
const TUNING_DEFAULTS: Dictionary[String, float] = {
	"item_radius_ratio": 0.25,
	"item_vertical_radius_ratio": 0.3,
	"item_avoid_reach_bl": 0.75,
	"item_avoid_weight": 2.0,
	"item_around_weight": 1.0,
	"item_around_hold_s": 1.0,
	"item_cross_slack": 0.15,
	"item_cross_pitch_fraction": 0.6,
	"item_cross_run_bl": 1.0,
	"item_cross_hold_s": 1.0,
	"item_tight_margin_m": 0.001,
	"recovery_search_m": 1.0,
	"unstick_target_tries": 8.0,
	"item_gate_ratio": 1.05,
	"item_creep_fraction": 0.25,
	"item_creep_zone_factor": 3.0,
	"item_push_cap": 1.5,
	"item_face_push_reach": 0.5,
	"item_touch_m": 0.002,
	"item_escape_refresh_ratio": 0.5,
	"item_escape_depth_ratio": 0.05,
}
## The properties ADR 0016 Amendment 2 removed (the pitch floor replaced the climb weight, the
## clamp no longer lifts) and the one it renamed (item_release_slack to item_cross_slack).
const REMOVED_TUNING: PackedStringArray = [
	"item_climb_weight",
	"item_clear_margin",
	"item_release_slack",
]
const ANGEL_VERTICAL_RATIO := 0.5
const ANGEL_HORIZONTAL_RATIO := 0.18


static func script_of(path: String) -> GDScript:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as GDScript


## True when the obstacle classes and the sim seam exist (the tests assert this first, so a missing
## implementation is one clear failure and not a runtime script error).
static func available() -> bool:
	return (
		script_of(OBSTACLE_PATH) != null
		and script_of(OBSTACLES_PATH) != null
		and declares(SIM_PATH, "set_obstacles")
	)


static func declares(path: String, function_name: String) -> bool:
	var script: GDScript = script_of(path)
	if script == null:
		return false
	for entry: Dictionary in script.get_script_method_list():
		if entry["name"] == StringName(function_name):
			return true
	return false


static func missing_message() -> String:
	return "the #168 obstacle classes or FishSwimSim.set_obstacles are missing (ADR 0016)"


## One FishSwimObstacle from plain numbers (the test-only boxes of the BA decisions).
static func obstacle(
	uid: String, centre: Vector2, half_size: Vector2, angle: float, top_m: float
) -> Object:
	var script: GDScript = script_of(OBSTACLE_PATH)
	if script == null:
		return null
	return script.call("create", uid, centre, half_size, angle, top_m) as Object


## One FishSwimObstacle of a placed item; null when unusable.
static func from_item(item: PlacedItem, definition: ItemDefinition, surface_m: float) -> Object:
	var script: GDScript = script_of(OBSTACLE_PATH)
	if script == null:
		return null
	return script.call("from_item", item, definition, surface_m) as Object


## A FishSwimObstacles set of a list of FishSwimObstacle objects.
static func set_of(list: Array) -> Object:
	var script: GDScript = script_of(OBSTACLES_PATH)
	var element: GDScript = script_of(OBSTACLE_PATH)
	if script == null or element == null:
		return null
	var typed: Array = Array([], TYPE_OBJECT, &"RefCounted", element)
	typed.append_array(list)
	return script.call("create", typed) as Object


static func empty_set() -> Object:
	var script: GDScript = script_of(OBSTACLES_PATH)
	return null if script == null else script.new() as Object


static func from_items(items: Array[PlacedItem], catalog: ItemCatalog, surface: Callable) -> Object:
	var script: GDScript = script_of(OBSTACLES_PATH)
	if script == null:
		return null
	return script.call("from_items", items, catalog, surface) as Object


## PlacementRules.is_usable(definition, item); null while it is still private.
static func is_usable(definition: ItemDefinition, item: PlacedItem) -> Variant:
	var script: GDScript = script_of(PLACEMENT_PATH)
	if script == null or not declares(PLACEMENT_PATH, "is_usable"):
		return null
	return script.call("is_usable", definition, item)


## A number property of the shipped FishSwimTuning, MISSING_NUMBER while the property is missing.
static func tuning_number(tuning: Resource, field: String) -> float:
	if tuning == null:
		return MISSING_NUMBER
	for entry: Dictionary in tuning.get_property_list():
		if entry["name"] == field:
			return float(tuning.get(field))
	return MISSING_NUMBER


## The vertical avoidance ratio of a species: its entry of the per-species dictionary, else the
## default ratio (plan section 3).
static func vertical_ratio(tuning: Resource, species_id: StringName) -> float:
	var by_species: Variant = tuning.get("item_vertical_radius_ratio_by_species")
	if by_species is Dictionary and (by_species as Dictionary).has(species_id):
		return float((by_species as Dictionary)[species_id])
	return tuning_number(tuning, "item_vertical_radius_ratio")


## The horizontal avoidance ratio of a species: its entry of the per-species dictionary, else the
## default ratio (BA decision after the owner playtest of #172).
static func horizontal_ratio(tuning: Resource, species_id: StringName) -> float:
	var by_species: Variant = tuning.get("item_horizontal_radius_ratio_by_species")
	if by_species is Dictionary and (by_species as Dictionary).has(species_id):
		return float((by_species as Dictionary)[species_id])
	return tuning_number(tuning, "item_radius_ratio")


## True while the fish `uid` is committed to cross the item `item_uid` (FishSwimSim.is_crossing, the
## read-only seam of ADR 0016 Amendment 2).
static func crossing(sim: Object, uid: String, item_uid: String) -> bool:
	return bool(sim.call("is_crossing", uid, item_uid))


static func set_obstacles(sim: Object, obstacles: Object) -> void:
	sim.call("set_obstacles", obstacles)
