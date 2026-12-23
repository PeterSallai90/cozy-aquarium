class_name RoomCorner
extends Node3D
## The cozy room corner: room, cabinet, lamp, the displayed tank and the build camera. It also
## hosts the placement system (ADR 0012), which draws and edits the placed items in the tank frame
## and is told the tank and the substrate shown here, and the fish view (#34), which draws the fish
## of the model in the tank frame.
## Reads the model, never writes it. When the model changes the tank (or is reset), the room swaps
## tank, cabinet and lamp for the ones of the new tank and frames the default view again.

const CABINET_TOP_HEIGHT_M: float = 0.75
## Cabinet margin around the tank exterior on every side; the same rule as the cabinet generator.
const CABINET_MARGIN_M: float = 0.025
## Room origin to the inner face of the back wall, and the gap between wall and cabinet back.
const BACK_WALL_Z_M: float = -0.215
const SIDE_WALL_X_M: float = -0.85
const WALL_GAP_M: float = 0.035
const CAMERA_HFOV_DEG: float = 50.0
const CAMERA_ELEVATION_DEG: float = 5.0
const CAMERA_WIDTH_SHARE: float = 0.85
const CAMERA_MAX_KEEP_WIDTH_ASPECT: float = 16.0 / 9.0
## ADR 0006: share of the half screen height kept free above and below the framed points.
const CAMERA_FIT_MARGIN: float = 0.02
const NO_TANK_PIVOT_HEIGHT_M: float = 0.2
const FOG_SETTINGS_PATH: String = "res://scenes/tank/water_fog_settings.tres"
const CAUSTIC_SETTINGS_PATH: String = "res://scenes/tank/water_caustic_settings.tres"
const NO_TANK_EXTERIOR_M: Vector3 = Vector3(0.66, 0.36, 0.36)

var _model: AquariumModel = null
var _catalog: TankCatalog = null
var _substrates: SubstrateCatalog = null
var _fog_settings: WaterFogSettings = null
var _caustic_settings: WaterCausticSettings = null
var _displayed_tank_id: StringName = &""
var _displayed_tank: TankDefinition = null
## Assembled substrate beds and baked data for the session, shared by the bed of every tank shown.
var _substrate_cache: SubstrateBedCache = SubstrateBedCache.new()
var _camera_distance: float = 0.0
## The tank instance made while resolving the definition; _show_tank adds it to the room.
var _resolved_tank: Node3D = null
var _history: CommandHistory = null
var _item_source: ItemCatalogSource = null

@onready var _camera: BuildCamera = $BuildCamera
@onready var _walls: WallCutaway = $WallCutaway
@onready var _placement: PlacementSystem = $Placement
@onready var _fish: FishView = $Fish
@onready var _fish_labels: FishLabelView = $FishLabels


## Optional, before the node enters the tree. Without it the room uses a new model, the catalog
## directory, the shared default fog settings and the shared default caustic settings
## (CAUSTIC_SETTINGS_PATH). fog_settings, caustic_settings and substrates are all optional; null
## selects the default. history and items (the shared item catalog source) go to the placement
## system, which has fallbacks for both.
func setup(
	model: AquariumModel,
	catalog: TankCatalog,
	fog_settings: WaterFogSettings = null,
	caustic_settings: WaterCausticSettings = null,
	substrates: SubstrateCatalog = null,
	history: CommandHistory = null,
	items: ItemCatalogSource = null
) -> void:
	_history = history
	_item_source = items
	_model = model
	_catalog = catalog
	_substrates = substrates
	_fog_settings = fog_settings
	_caustic_settings = caustic_settings


func _ready() -> void:
	if _model == null:
		_model = AquariumModel.new()
	if _catalog == null:
		_catalog = TankCatalog.load_dir()
	if _substrates == null:
		_substrates = SubstrateCatalog.load_dir()
	if _fog_settings == null:
		_fog_settings = load(FOG_SETTINGS_PATH) as WaterFogSettings
	if _caustic_settings == null:
		_caustic_settings = load(CAUSTIC_SETTINGS_PATH) as WaterCausticSettings
	_setup_fog()
	if _item_source == null:
		_item_source = ItemCatalogSource.new()
	_placement.setup(
		_model, _history, _item_source, PlacementRules.new(_catalog, _item_source, _substrates)
	)
	_fish.setup(_model, _catalog, _substrates, null, null, _item_source)
	_fish_labels.setup(_model, _fish)
	_model.tank_changed.connect(_on_tank_changed)
	_model.model_reset.connect(_show_tank)
	_model.substrate_changed.connect(_on_substrate_changed)
	EventBus.aquarium_opened.connect(_on_aquarium_opened)
	_show_tank()
	_register_walls()
	get_viewport().size_changed.connect(_apply_projection)
	_apply_projection()


## Gives the room its own Environment copy (the shared resource is never changed) and applies the
## fog settings to it and to the froxel globals; later applications come through the signal.
func _setup_fog() -> void:
	if _fog_settings == null:
		return
	var holder: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if holder != null and holder.environment != null:
		holder.environment = holder.environment.duplicate() as Environment
	_fog_settings.applied.connect(_on_fog_applied)
	_on_fog_applied()


func _on_fog_applied() -> void:
	var holder: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if holder != null:
		_fog_settings.apply_to_environment(holder.environment)
	_fog_settings.apply_to_rendering_server()


## The id of the tank that is shown; empty when no tank is shown.
func get_displayed_tank_id() -> StringName:
	return _displayed_tank_id


func _on_tank_changed(_tank_id: StringName) -> void:
	_show_tank()


## Another aquarium is open: it starts at the default front view, without easing.
func _on_aquarium_opened() -> void:
	_camera.go_home(true)


## Replaces tank, cabinet and lamp by the ones of the tank the model asks for, frames the default
## view and announces the displayed tank.
func _show_tank() -> void:
	for node_name: StringName in [&"Tank", &"Cabinet", &"Lamp"]:
		var old: Node = get_node_or_null(NodePath(node_name))
		if old != null:
			remove_child(old)
			old.queue_free()
	_resolved_tank = null
	var definition: TankDefinition = _resolve_tank()
	var stand_z: float = 0.0
	if definition != null:
		stand_z = _stand_z(definition)
	_add_furniture(&"Cabinet", definition, stand_z)
	_displayed_tank_id = &""
	_displayed_tank = null
	var tank: Node3D = _resolved_tank
	var water: TankWater = null
	_resolved_tank = null
	if tank != null:
		tank.name = &"Tank"
		tank.position = Vector3(0.0, CABINET_TOP_HEIGHT_M + definition.glass_thickness_m, stand_z)
		water = tank.get_node_or_null("WaterVolume") as TankWater
		if water != null:
			water.build(definition, _fog_settings, _caustic_settings)
		add_child(tank)
		_displayed_tank_id = definition.id
		_displayed_tank = definition
		_placement.set_tank(definition, tank.global_transform)
		_fish.global_transform = tank.global_transform
		_fish_labels.global_transform = tank.global_transform
		_fish.visible = _fish.has_tank()
		_apply_substrate()
	if tank == null:
		_placement.set_tank(null, global_transform)
		_fish.visible = false
	var lamp: Node3D = _add_furniture(&"Lamp", definition, stand_z)
	var mount: Node3D = null
	if tank != null:
		mount = tank.get_node_or_null("lamp_mount") as Node3D
	if mount != null:
		lamp.global_transform = mount.global_transform
		if water != null:
			water.set_key_light(lamp.get_node_or_null("KeyLight") as SpotLight3D)
	elif tank == null:
		lamp.position = Vector3(0.0, 0.0, stand_z)
	var solids: Array[AABB] = []
	if tank != null:
		solids.append_array(_tank_solids(definition, stand_z, mount != null, lamp))
	elif definition != null:
		_append_solid(
			solids,
			CameraSolids.cabinet_box(definition, CABINET_TOP_HEIGHT_M, CABINET_MARGIN_M, stand_z)
		)
	_frame_camera(definition, stand_z, solids)
	EventBus.tank_displayed.emit(_displayed_tank_id)


func _on_substrate_changed(_substrate_id: StringName, _colour: Color) -> void:
	_apply_substrate()


## Shows the model's substrate on the bed of the shown tank (Tank/SubstrateAnchor/Substrate, made
## here when the tank has none). The bed decides between a tint change, a swap of a type it has
## built and a new build. An empty or unknown id shows the default type with its default colour,
## silently (ADR 0010). Reads the model only.
func _apply_substrate() -> void:
	var tank: Node = get_node_or_null("Tank")
	if tank == null or _displayed_tank == null:
		return
	var anchor: Node3D = tank.get_node_or_null("SubstrateAnchor") as Node3D
	if anchor == null:
		return
	var bed: SubstrateBed = anchor.get_node_or_null("Substrate") as SubstrateBed
	if bed == null:
		bed = SubstrateBed.new()
		bed.name = &"Substrate"
		bed.setup(_substrate_cache)
		anchor.add_child(bed)
	var id: StringName = _model.get_substrate_id()
	var colour: Color = _model.get_substrate_colour()
	var definition: SubstrateDefinition = _substrates.resolve(id)
	if definition == null:
		return
	if definition.id != id:
		colour = definition.default_colour
	_placement.set_substrate(definition)
	bed.show_type(_displayed_tank, definition, colour)


## The definition to show: the model's tank, else the default tank (one warning for an unknown id,
## one error for a tank without a loadable scene). Null when not even the default exists. When the
## default has no loadable scene either, its definition is still returned: the room then shows
## its furniture without a tank.
func _resolve_tank() -> TankDefinition:
	var default_id: StringName = AquariumModel.DEFAULT_TANK_ID
	var wanted: StringName = _model.get_tank_id()
	var definition: TankDefinition = _catalog.get_definition(wanted)
	if definition == null:
		push_warning(
			'RoomCorner: unknown tank id "%s"; showing the default tank "%s"' % [wanted, default_id]
		)
		definition = _catalog.get_definition(default_id)
	if _can_instantiate(definition):
		return definition
	if definition != null and definition.id != default_id:
		push_error(
			(
				'RoomCorner: tank "%s" has no loadable scene; showing the default tank "%s"'
				% [definition.id, default_id]
			)
		)
		definition = _catalog.get_definition(default_id)
		if _can_instantiate(definition):
			return definition
	push_error(
		(
			(
				'RoomCorner: default tank "%s" has no loadable scene; '
				+ "showing the room without a tank"
			)
			% default_id
		)
	)
	return definition


func _can_instantiate(definition: TankDefinition) -> bool:
	if definition == null:
		return false
	var instance: Node3D = _instantiate(definition.scene)
	if instance == null:
		return false
	_resolved_tank = instance
	return true


## The scene root, or null when there is no scene or its root is not a Node3D.
func _instantiate(scene: PackedScene) -> Node3D:
	if scene == null:
		return null
	var instance: Node = scene.instantiate()
	if instance == null:
		return null
	if not instance is Node3D:
		instance.free()
		return null
	return instance as Node3D


## Adds the cabinet or the lamp of the definition under the given name; an empty Node3D stands in
## when there is no scene, so the room always has both nodes.
func _add_furniture(node_name: StringName, definition: TankDefinition, stand_z: float) -> Node3D:
	var scene: PackedScene = null
	if definition != null:
		scene = definition.cabinet_scene if node_name == &"Cabinet" else definition.lamp_scene
	var node: Node3D = _instantiate(scene)
	if node == null:
		node = Node3D.new()
	node.name = node_name
	if node_name == &"Cabinet":
		node.position = Vector3(0.0, 0.0, stand_z)
	add_child(node)
	return node


## The cabinet stands with its back WALL_GAP_M from the back wall; the tank, the lamp and the
## camera pivot follow it.
func _stand_z(definition: TankDefinition) -> float:
	var depth: float = definition.get_exterior_size_m().z + 2.0 * CABINET_MARGIN_M
	return BACK_WALL_Z_M + WALL_GAP_M + depth / 2.0


## Tank, cabinet and lamp as camera solids (room frame); zero boxes are dropped.
func _tank_solids(
	definition: TankDefinition, stand_z: float, has_mount: bool, lamp: Node3D
) -> Array[AABB]:
	var solids: Array[AABB] = []
	_append_solid(solids, CameraSolids.tank_box(definition, CABINET_TOP_HEIGHT_M, stand_z))
	_append_solid(
		solids,
		CameraSolids.cabinet_box(definition, CABINET_TOP_HEIGHT_M, CABINET_MARGIN_M, stand_z)
	)
	if has_mount:
		for box: AABB in CameraSolids.lamp_boxes(lamp, global_transform):
			_append_solid(solids, box)
	return solids


func _append_solid(solids: Array[AABB], box: AABB) -> void:
	if box.get_volume() > 0.0:
		solids.append(box)


func _frame_camera(definition: TankDefinition, stand_z: float, solids: Array[AABB]) -> void:
	var pivot: Vector3 = Vector3(0.0, CABINET_TOP_HEIGHT_M + NO_TANK_PIVOT_HEIGHT_M, stand_z)
	var exterior: Vector3 = NO_TANK_EXTERIOR_M
	var fit: float = 0.0
	if definition != null:
		exterior = definition.get_exterior_size_m()
		pivot.y = (
			CABINET_TOP_HEIGHT_M
			+ definition.glass_thickness_m
			+ definition.water_line_height_m / 2.0
		)
		fit = CameraFraming.fit_distance(
			_fit_points(definition, pivot.y),
			CAMERA_HFOV_DEG,
			CAMERA_ELEVATION_DEG,
			CAMERA_FIT_MARGIN
		)
	_camera_distance = maxf(
		CameraFraming.default_distance(
			exterior.x, exterior.z, CAMERA_HFOV_DEG, CAMERA_ELEVATION_DEG, CAMERA_WIDTH_SHARE
		),
		fit
	)
	var pan_definition: TankDefinition = definition if _displayed_tank_id != &"" else null
	_camera.set_bounds(
		CameraSolids.pan_box(pan_definition, CABINET_TOP_HEIGHT_M, stand_z, pivot), solids
	)
	_camera.set_framing(
		pivot, _camera_distance, pivot.y - CABINET_TOP_HEIGHT_M, CAMERA_ELEVATION_DEG
	)


## Gives the wall cutaway the two walls and their planes (normals into the room).
func _register_walls() -> void:
	var room: Node = get_node_or_null("Room")
	if room == null:
		return
	var back: Node = room.find_child("BackWall", true, false)
	var side: Node = room.find_child("SideWall", true, false)
	if back is GeometryInstance3D:
		var nodes: Array[GeometryInstance3D] = [back as GeometryInstance3D]
		var plane: Plane = Plane(Vector3(0.0, 0.0, 1.0), BACK_WALL_Z_M)
		_walls.add_wall(WallCutaway.BACK, nodes, global_transform * plane)
	if side is GeometryInstance3D:
		var nodes: Array[GeometryInstance3D] = [side as GeometryInstance3D]
		var plane: Plane = Plane(Vector3(1.0, 0.0, 0.0), SIDE_WALL_X_M)
		_walls.add_wall(WallCutaway.LEFT, nodes, global_transform * plane)


## The points that must stay on screen, relative to the pivot: the corners of the tank exterior
## with its rim trim, and the two front corners of the cabinet top (ADR 0006).
func _fit_points(definition: TankDefinition, pivot_y: float) -> PackedVector3Array:
	var exterior: Vector3 = definition.get_exterior_size_m()
	var low: float = CABINET_TOP_HEIGHT_M - pivot_y
	var high: float = (
		CABINET_TOP_HEIGHT_M
		+ definition.glass_thickness_m
		+ definition.interior_size_m.y
		+ definition.trim_size_m
		- pivot_y
	)
	var points: PackedVector3Array = PackedVector3Array()
	for side_x: float in [-1.0, 1.0]:
		for side_z: float in [-1.0, 1.0]:
			for y: float in [low, high]:
				points.append(Vector3(side_x * exterior.x / 2.0, y, side_z * exterior.z / 2.0))
		points.append(
			Vector3(
				side_x * (exterior.x / 2.0 + CABINET_MARGIN_M),
				low,
				exterior.z / 2.0 + CABINET_MARGIN_M
			)
		)
	return points


func _apply_projection() -> void:
	var size: Vector2 = get_viewport().get_visible_rect().size
	if size.y <= 0.0:
		return
	var aspect: float = size.x / size.y
	_camera.keep_aspect = CameraFraming.keep_aspect_for(aspect, CAMERA_MAX_KEEP_WIDTH_ASPECT)
	_camera.fov = CameraFraming.fov_for(aspect, CAMERA_HFOV_DEG, CAMERA_MAX_KEEP_WIDTH_ASPECT)
