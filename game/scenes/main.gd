extends Node3D
## The session: owns the live aquarium model and the undo history, and hands them to the room and
## the tank controls, the undo and redo buttons and the item actions. The undo and redo shortcuts
## are read by HistoryControls, the Delete key by placement (ADR 0008 Amendment 2). It also owns
## the save session with its autosave timer (ADR 0019) and opens the in-game menu on the Esc that
## nothing else used (Amendment 3).

var history: CommandHistory = null
## The save settings are injectable before the node enters the tree (tests): the folder of
## the save slots, the clock of the save stamps and func(path) -> Error that removes a file.
var save_folder: String = "user://saves/"
var save_clock: Callable = Callable()
var save_remover: Callable = Callable()
## func() -> Image, the picture of a save; injectable like the above. Without one the PictureTaker.
var save_picture_source: Callable = Callable()
## Injectable like the three above: whether a leftover autosave is asked about at game start.
## #223 removes it.
var recovery_at_start: bool = true

var _item_source: ItemCatalogSource = null

var _model: AquariumModel = null
var _catalog: TankCatalog = null
var _substrates: SubstrateCatalog = null
var _session: AquariumSession = null

@onready var _room: RoomCorner = $RoomCorner
@onready var _controls: TankControls = $Hud/TankControls
@onready var _menu: GameMenu = $Hud/GameMenu
@onready var _autosaver: Autosaver = $Autosaver
## The HUD groups behind the menu overlay.
@onready var _behind_menu: Array[Control] = [_controls, $Hud/HistoryControls, $Hud/ItemActions]


## The children exist but are not ready yet, so the services are handed over before their _ready.
func _enter_tree() -> void:
	_model = AquariumModel.new()
	_catalog = TankCatalog.load_dir()
	_substrates = SubstrateCatalog.load_dir()
	SubstrateSetup.apply_default(_model, _substrates)
	history = CommandHistory.new()
	_item_source = ItemCatalogSource.new()
	EventBus.bind_history(history)
	(get_node("RoomCorner") as RoomCorner).setup(
		_model, _catalog, null, null, _substrates, history, _item_source
	)
	(get_node("Hud/TankControls") as TankControls).setup(
		_model, _catalog, history, _substrates, null, _item_source
	)
	(get_node("Hud/HistoryControls") as HistoryControls).setup(history)
	(get_node("Hud/ItemActions") as ItemActions).setup(_model, _item_source)
	var store: SaveStore = SaveStore.new(save_clock, null, _substrates)
	var slots: SaveSlots = SaveSlots.new(save_folder, store, save_remover)
	# An injected source stands for the whole PictureTaker: no picture is requested then.
	var picture_request: Callable = Callable()
	if not save_picture_source.is_valid():
		var taker: PictureTaker = get_node("PictureTaker") as PictureTaker
		save_picture_source = taker.take
		picture_request = taker.request
	_session = AquariumSession.new(
		_model, history, slots, store, save_picture_source, picture_request
	)
	(get_node("Hud/GameMenu") as GameMenu).setup(_session, _model)
	(get_node("Autosaver") as Autosaver).setup(_session)


## The item catalog source shared by the item browser and placement; it loads on first need.
func get_item_source() -> ItemCatalogSource:
	return _item_source


## The live model of the session.
func get_model() -> AquariumModel:
	return _model


## The save session of the game.
func get_session() -> AquariumSession:
	return _session


func _ready() -> void:
	var version: String = GameVersion.read()
	print("Cozy Aquarium version %s" % (version if version != "" else "unknown"))
	# The room announced its tank before the controls were listening; tell them once.
	EventBus.tank_displayed.emit(_room.get_displayed_tank_id())
	_menu.opening.connect(_controls.close_panels)
	_menu.opened.connect(_set_hud_focus.bind(Control.FOCUS_BEHAVIOR_DISABLED))
	_menu.closed.connect(_set_hud_focus.bind(Control.FOCUS_BEHAVIOR_INHERITED))
	_autosaver.failed.connect(_menu.show_autosave_failed)
	_autosaver.blocked.connect(_menu.show_autosave_blocked)
	if recovery_at_start and _session.has_leftover():
		_menu.ask_recovery_at_start()


## Closing the window leaves the aquarium (#215 B6); the game then quits by itself.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _session != null:
		_session.leave()


## The last step of Esc (ADR 0008 Amendment 3): the root is called after the whole HUD and after
## placement, so the key arrives here only when nothing else stepped back.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	var tree: SceneTree = get_tree()
	if (
		WorldInput.is_blocked(tree)
		or WorldInput.is_gesture_running(tree)
		or WorldInput.is_text_focused(get_viewport())
	):
		return
	_menu.open()
	get_viewport().set_input_as_handled()


func _set_hud_focus(behavior: Control.FocusBehaviorRecursive) -> void:
	for group: Control in _behind_menu:
		group.focus_behavior_recursive = behavior


## A running autosave ends before the game does.
func _exit_tree() -> void:
	_session.shutdown()
	EventBus.unbind_history()
