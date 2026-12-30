class_name TankDetails
extends PanelContainer
## Panel with the aquarium name and the data of the tank the room displays: name, description,
## interior size, water level, nominal volume and glass thickness. The tank data is read only and
## comes from the catalog; broken data shows the Unknown placeholder. The aquarium name can be
## renamed, which runs RenameAquariumCommand through the history (#69).

signal close_requested

const PANEL_WIDTH: float = 360.0

var _model: AquariumModel = null
var _catalog: TankCatalog = null
var _history: CommandHistory = null
var _texts: SaveTexts = SaveTexts.new()
var _displayed_id: StringName = &""

@onready var _rows: VBoxContainer = $Layout/Rows
@onready var _fallback: Label = $Layout/FallbackLabel
@onready var _close: Button = $Layout/CloseButton
@onready var _name_label: Label = $Layout/AquariumName/Line/AquariumNameLabel
@onready var _editor: NameEditor = $Layout/AquariumName/Line/NameEditor


func _ready() -> void:
	for row: Node in _rows.get_children():
		(row.get_node("ValueLabel") as Label).auto_translate_mode = (
			Node.AUTO_TRANSLATE_MODE_DISABLED
		)
	_editor.set_name_label(_name_label)
	_editor.rename_requested.connect(_on_rename_requested)
	_editor.open_changed.connect(_wire_focus)
	_wire_focus()
	_close.pressed.connect(close_requested.emit)
	EventBus.tank_displayed.connect(set_displayed_tank)
	EventBus.language_changed.connect(_on_language_changed)
	visibility_changed.connect(_on_visibility_changed)
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		refresh()


## May be called any time; refreshes. Without a history the name cannot be changed.
func setup(model: AquariumModel, catalog: TankCatalog, history: CommandHistory = null) -> void:
	if model != _model:
		if _model != null:
			_model.name_changed.disconnect(_on_name_changed)
			_model.model_reset.disconnect(_on_model_reset)
		if model != null:
			model.name_changed.connect(_on_name_changed)
			model.model_reset.connect(_on_model_reset)
	_model = model
	_catalog = catalog
	_history = history
	refresh()


func set_displayed_tank(tank_id: StringName) -> void:
	_displayed_id = tank_id
	refresh()


func focus_start() -> void:
	_close.grab_focus()


## Rebuilds every value text and the note; never creates or frees nodes.
func refresh() -> void:
	if not is_node_ready():
		return
	var model_id: StringName = _model.get_tank_id() if _model != null else &""
	var definition: TankDefinition = null
	if _displayed_id != &"" and _catalog != null:
		definition = _catalog.get_definition(_displayed_id)
	_fallback.visible = definition == null or _displayed_id != model_id
	if definition == null and _catalog != null:
		definition = _catalog.get_definition(AquariumModel.DEFAULT_TANK_ID)
	_fill(definition)
	_show_aquarium_name()


func _show_aquarium_name() -> void:
	var stored: String = _model.get_aquarium_name() if _model != null else ""
	var full: String = _texts.aquarium_label(stored)
	_name_label.text = FishNameText.display(full)
	_name_label.tooltip_text = full
	# A typed name may be any length, so it is clipped; the default label is a translation and,
	# like every text of this panel, is shown in full.
	var typed: bool = not NameRules.is_blank(NameRules.single_line(stored))
	_name_label.clip_text = typed
	_name_label.text_overrun_behavior = (
		TextServer.OVERRUN_TRIM_ELLIPSIS if typed else TextServer.OVERRUN_NO_TRIMMING
	)
	_editor.show_name("aquarium", stored, tr("save.default_name"))


## Tab and Shift+Tab run through the name controls and Close, and wrap inside the panel.
func _wire_focus() -> void:
	var order: Array[Control] = _editor.get_focus_controls()
	order.append(_close)
	for index: int in order.size():
		var next: Control = order[(index + 1) % order.size()]
		var previous: Control = order[(index + order.size() - 1) % order.size()]
		order[index].focus_next = order[index].get_path_to(next)
		order[index].focus_previous = order[index].get_path_to(previous)


## The editor's command: the model's name_changed closes the field. A busy history leaves it open.
func _on_rename_requested(aquarium_name: String) -> void:
	if _model == null or _history == null or _history.is_busy():
		return
	_history.execute(RenameAquariumCommand.new(_model, aquarium_name))


func _on_name_changed(_aquarium_name: String) -> void:
	if is_node_ready():
		_show_aquarium_name()


## A loaded aquarium closes the field, also when it has the same name.
func _on_model_reset() -> void:
	if not is_node_ready():
		return
	_editor.close()
	refresh()


func _fill(definition: TankDefinition) -> void:
	var values: Array[String] = []
	if definition == null:
		for i: int in 8:
			values.append(tr("number.unknown"))
	else:
		values = [
			_text_or_unknown(definition.name_key),
			_text_or_unknown(definition.description_key),
			_cm_text(definition.interior_size_m.x, 0),
			_cm_text(definition.interior_size_m.z, 0),
			_cm_text(definition.interior_size_m.y, 0),
			_cm_text(definition.water_line_height_m, 0),
			_litres_text(definition.volume_litres),
			_cm_text(definition.glass_thickness_m, 1),
		]
	var rows: Array[Node] = _rows.get_children()
	for i: int in mini(rows.size(), values.size()):
		(rows[i].get_node("ValueLabel") as Label).text = values[i]


func _on_language_changed(_language: String) -> void:
	refresh()


func _on_visibility_changed() -> void:
	if visible:
		refresh()


func _cm_text(metres: float, decimals: int) -> String:
	if not is_finite(metres) or metres <= 0.0:
		return tr("number.unknown")
	var factor: float = pow(10.0, decimals)
	var cm: float = roundf(metres * 100.0 * factor) / factor
	if cm <= 0.0:
		return tr("number.unknown")
	return tr("unit.cm") % Localization.local_format().format_number(cm, decimals)


func _litres_text(litres: int) -> String:
	if litres <= 0:
		return tr("number.unknown")
	return tr("unit.litre") % Localization.local_format().format_number(litres, 0)


func _text_or_unknown(key: String) -> String:
	return tr("number.unknown") if key.is_empty() else tr(key)
