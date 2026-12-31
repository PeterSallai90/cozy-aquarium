# gdlint: disable=max-public-methods
extends RefCounted
## Drives the in-game menu, the slot list and the question dialog (#214) in the real main scene.
##
## Contract (names beyond the technical plan are fixed here and only here):
## - Main has the injectable properties save_folder (String, default user://saves/), save_clock
##   (Callable returning a stamp) and save_remover (Callable(path) -> Error, handed to SaveSlots).
##   They are set before the scene enters the tree.
## - Hud/GameMenu, with these nodes found by name below it: Button "MenuButton", Control
##   "Overlay" (hidden while the menu is closed), "SaveNotice", "SaveList", "SettingsScreen" and
##   "SaveQuestionDialog". The list, the settings screen and the dialog are inside the overlay.
## - The list holds a ScrollContainer. Every row has one Load and one Delete button.
## - The load question shows save.load.title, one of the two bodies and exactly two buttons,
##   save.load.cancel (focused) and save.load.confirm.
## #215: main has the injectable recovery_at_start (the rig sets false unless a test asks for the
## start question), get_session() and the node "Autosaver".
## #241: Overlay also holds "SaveSlotPicker". Its rows are SaveRow nodes with one "Save here"
## button each. open() does not ask for the picker, so that only the tests that need it fail
## without it.
## Buttons are found by the text they show, and texts are read from all visible Labels and
## Buttons, so no other node name matters.
## #242: Overlay also holds "SaveNameStep", which New save opens, with "TitleLabel", "NameField",
## the button menu.game.save and the button save.slot.cancel. A SaveRow holds "NameLabel",
## "AquariumLabel", the button "RenameSaveButton" and a NameEditor.

const Rig := preload("res://tests/helpers/placement_rig.gd")
const Session := preload("res://tests/helpers/placement_session.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const RenameCommand := preload("res://tests/helpers/commands/rename_command.gd")

const MainScene := preload("res://tests/helpers/main_scene.gd")

var suite: GdUnitTestSuite = null
var main: Node = null
var menu: Control = null
## The placement session on main: input, model, history, camera.
var s: Session = null
var folder: String = ""
var stamp: String = "2026-11-20T10:00:00Z"
var fail_remove: bool = false
## #215: whether the question about a leftover autosave is asked at game start.
var recovery_at_start: bool = false
## #227: the func() -> Image of the save pictures; without one main keeps its own.
var picture_source: Callable = Callable()

var _saved_window_size: Vector2i = Vector2i.ZERO


## Opens main on the folder. False (with a failed assert) while the feature is missing; main is
## not added to the tree unless it took the folder, so a test never touches the player's saves.
func open(test_suite: GdUnitTestSuite, save_folder: String) -> bool:
	suite = test_suite
	folder = save_folder
	_saved_window_size = suite.get_tree().root.size
	suite.get_tree().root.size = Rig.WINDOW
	main = MainScene.instantiate(folder)
	if str(main.get("save_folder")) != folder:
		main.free()
		main = null
		_fail("Main has no save_folder")
		return false
	var clock: Callable = func() -> String: return stamp
	var remover: Callable = func(path: String) -> Error:
		return ERR_CANT_CREATE if fail_remove else DirAccess.remove_absolute(path)
	main.set("save_clock", clock)
	main.set("save_remover", remover)
	main.set("recovery_at_start", recovery_at_start)
	if picture_source.is_valid():
		if not "save_picture_source" in main:
			main.free()
			main = null
			_fail("Main has no save_picture_source")
			return false
		main.set("save_picture_source", picture_source)
	suite.add_child(main)
	suite.auto_free(main)
	await frames()
	menu = main.get_node_or_null("Hud/GameMenu") as Control
	if menu == null:
		_fail("Main has no Hud/GameMenu")
		return false
	s = Rig.attach(main)
	for node_name: String in [
		"MenuButton", "Overlay", "SaveNotice", "SaveList", "SettingsScreen", "SaveQuestionDialog"
	]:
		if part(node_name) == null:
			var message: String = "GameMenu has no %s" % node_name
			_fail(message)
			return false
	return true


static func _fail(message: String) -> void:
	GdUnitTestSuite.assert_bool(false).override_failure_message(message).is_true()


func close() -> void:
	Rig.close(s)
	if _saved_window_size != Vector2i.ZERO:
		suite.get_tree().root.size = _saved_window_size


func frames() -> void:
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame


# --- nodes ----------------------------------------------------------------------------------


func part(node_name: String) -> Control:
	return menu.find_child(node_name, true, false) as Control


func menu_button() -> Button:
	return part("MenuButton") as Button


func overlay() -> Control:
	return part("Overlay")


func save_list() -> Control:
	return part("SaveList")


func dialog() -> Control:
	return part("SaveQuestionDialog")


func settings_screen() -> Control:
	return part("SettingsScreen")


func is_shown(node_name: String) -> bool:
	var node: Control = part(node_name)
	return node != null and node.is_visible_in_tree()


func menu_open() -> bool:
	return is_shown("Overlay")


func list_open() -> bool:
	return is_shown("SaveList")


func dialog_open() -> bool:
	return is_shown("SaveQuestionDialog")


static func shown(control: Control) -> String:
	return control.atr(str(control.get("text")))


static func translated(key: String) -> String:
	return str(TranslationServer.translate(key))


## The visible Labels and Buttons at and below the node, queued ones left out.
static func text_controls(root: Node) -> Array[Control]:
	var result: Array[Control] = []
	var nodes: Array[Node] = [root]
	nodes.append_array(root.find_children("*", "Control", true, false))
	for node: Node in nodes:
		if not (node is Label or node is Button or node is RichTextLabel):
			continue
		if not node.is_queued_for_deletion() and (node as Control).is_visible_in_tree():
			result.append(node as Control)
	return result


static func texts(root: Node) -> Array[String]:
	var result: Array[String] = []
	for control: Control in text_controls(root):
		result.append(shown(control))
	return result


func has_text(root: Node, text: String) -> bool:
	return "\n".join(PackedStringArray(texts(root))).contains(text)


func shows(key: String) -> bool:
	return has_text(menu, translated(key))


## True when the note itself shows the text; a list row with the same error text does not count.
func notice_shows(key: String) -> bool:
	return is_shown("SaveNotice") and has_text(part("SaveNotice"), translated(key))


static func buttons(root: Node, key: String) -> Array[Button]:
	var result: Array[Button] = []
	for control: Control in text_controls(root):
		if control is Button and shown(control) == translated(key):
			result.append(control as Button)
	return result


## A button of the menu page: in the overlay, outside the list, the settings and the dialog.
func menu_entry(key: String) -> Button:
	for button: Button in buttons(overlay(), key):
		var inside: bool = false
		for other: Control in [save_list(), settings_screen(), dialog(), picker(), name_step()]:
			inside = inside or (other != null and other.is_ancestor_of(button))
		if not inside:
			return button
	return null


# --- driving --------------------------------------------------------------------------------


## Presses a button; a missing or hidden one fails the test.
func press(button: Button, what: String = "button") -> bool:
	if button == null or not button.is_visible_in_tree() or button.disabled:
		var message: String = "no usable %s" % what
		_fail(message)
		return false
	button.pressed.emit()
	await frames()
	return true


func open_menu() -> bool:
	return await press(menu_button(), "MenuButton")


func choose(key: String) -> bool:
	return await press(menu_entry(key), "menu entry %s" % key)


func open_list() -> bool:
	if not menu_open():
		await open_menu()
	return await choose("menu.game.load")


func esc() -> void:
	s.esc()
	await frames()


## Changes the aquarium by a command, so that it is unsaved.
func rename(new_name: String) -> void:
	s.history.execute(RenameCommand.new(s.model, new_name))
	await frames()


## One entry per slot row, in list order: {"row", "load", "delete"}.
func rows() -> Array[Dictionary]:
	var deletes: Array[Button] = buttons(save_list(), "save.list.delete")
	var result: Array[Dictionary] = []
	for delete_button: Button in deletes:
		var row: Node = delete_button
		while row.get_parent() != save_list() and _holds_only(row.get_parent(), delete_button):
			row = row.get_parent()
		var loads: Array[Button] = buttons(row, "save.list.load")
		(
			result
			. append(
				{
					"row": row as Control,
					"load": loads[0] if not loads.is_empty() else null,
					"delete": delete_button,
				}
			)
		)
	return result


static func _holds_only(node: Node, delete_button: Button) -> bool:
	return buttons(node, "save.list.delete") == [delete_button]


## The row that shows the text; an empty Dictionary (and a failed test) when none does.
func row_with(text: String) -> Dictionary:
	for entry: Dictionary in rows():
		if has_text(entry["row"] as Control, text):
			return entry
	var message: String = "no row shows '%s' in %s" % [text, texts(save_list())]
	_fail(message)
	return {}


func press_load(text: String) -> bool:
	var entry: Dictionary = row_with(text)
	return not entry.is_empty() and await press(entry["load"], "Load of %s" % text)


func press_delete(text: String) -> bool:
	var entry: Dictionary = row_with(text)
	return not entry.is_empty() and await press(entry["delete"], "Delete of %s" % text)


func answer(key: String) -> bool:
	var found: Array[Button] = buttons(dialog(), key)
	return await press(found[0] if not found.is_empty() else null, "dialog answer %s" % key)


## The texts of all buttons the open question offers.
func dialog_buttons() -> Array[String]:
	var result: Array[String] = []
	for control: Control in text_controls(dialog()):
		if control is Button:
			result.append(shown(control))
	return result


# --- the slot picker (#241) -----------------------------------------------------------------


func picker() -> Control:
	return part("SaveSlotPicker")


func picker_open() -> bool:
	return is_shown("SaveSlotPicker")


## True when the picker is open; else the test fails.
func expect_picker() -> bool:
	if picker_open():
		return true
	_fail("the slot picker is not open")
	return false


## Focuses the button and presses it, as a player does, so that the focus has somewhere to
## come back to.
func activate(button: Button, what: String = "button") -> bool:
	if button != null and button.is_visible_in_tree() and not button.disabled:
		button.grab_focus()
	return await press(button, what)


## Opens the picker from the menu, by "Save as…" or, without an own slot, by Save.
func open_picker(key: String = "menu.game.save_as") -> bool:
	if not menu_open():
		await open_menu()
	return await activate(menu_entry(key), "menu entry %s" % key) and expect_picker()


## The one button of the picker with the text; null when there is none.
func picker_button(key: String) -> Button:
	if picker() == null:
		return null
	var found: Array[Button] = buttons(picker(), key)
	return found[0] if not found.is_empty() else null


## New save, then the name step (#242): `label` goes into its field, then Save.
func choose_new(label: String = "") -> bool:
	if not await open_name_step():
		return false
	var field: LineEdit = step_field()
	if field == null:
		_fail("the name step has no NameField")
		return false
	if not label.is_empty():
		field.text = label
	return await activate(step_button("menu.game.save"), "Save of the name step")


## Presses New save; true when the name step is open, else the test fails.
func open_name_step() -> bool:
	if not expect_picker() or not await activate(picker_button("save.slot.new"), "New save"):
		return false
	if name_step_open():
		return true
	_fail("New save opened no SaveNameStep")
	return false


func name_step() -> Control:
	return part("SaveNameStep")


func name_step_open() -> bool:
	return is_shown("SaveNameStep")


func step_field() -> LineEdit:
	if name_step() == null:
		return null
	return name_step().find_child("NameField", true, false) as LineEdit


## The one button of the name step with the text; null when there is none.
func step_button(key: String) -> Button:
	if name_step() == null:
		return null
	var found: Array[Button] = buttons(name_step(), key)
	return found[0] if not found.is_empty() else null


# --- the rows with two names (#242) ---------------------------------------------------------


## The rows of the slot list, in order.
func list_rows() -> Array[SaveRow]:
	var result: Array[SaveRow] = []
	if save_list() == null:
		return result
	for node: Node in save_list().find_children("*", "PanelContainer", true, false):
		if node is SaveRow and not node.is_queued_for_deletion():
			result.append(node as SaveRow)
	return result


## The row of the list whose first name line is `name_text`; null (failed test) when none is.
func list_row(name_text: String) -> SaveRow:
	var seen: Array[String] = []
	for row: SaveRow in list_rows():
		seen.append(line_text(row, "NameLabel"))
		if seen.back() == name_text:
			return row
	_fail("no list row is named '%s' in %s" % [name_text, seen])
	return null


static func line(row: Node, node_name: String) -> Label:
	return row.find_child(node_name, true, false) as Label


## What the line shows; "<missing>" without the node, "<hidden>" while it is not visible.
static func line_text(row: Node, node_name: String) -> String:
	var label: Label = line(row, node_name)
	if label == null:
		return "<missing>"
	return shown(label) if label.is_visible_in_tree() else "<hidden>"


## The first save of an aquarium without an own slot: Save, then New save.
func first_save() -> bool:
	return await choose("menu.game.save") and await choose_new()


func picker_cancel() -> bool:
	return expect_picker() and await activate(picker_button("save.slot.cancel"), "picker Cancel")


## One entry per row of the picker, in list order: {"row", "choose"}.
func picker_rows() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if picker() == null:
		return result
	for button: Button in buttons(picker(), "save.slot.choose"):
		var row: Node = button
		while row != picker() and not row is SaveRow:
			row = row.get_parent()
		result.append({"row": row as Control, "choose": button})
	return result


## The row of the picker that shows the text; empty (and a failed test) when none does.
func picker_row(text: String) -> Dictionary:
	for entry: Dictionary in picker_rows():
		if has_text(entry["row"] as Control, text):
			return entry
	var seen: Array[String] = texts(picker()) if picker() != null else []
	_fail("no picker row shows '%s' in %s" % [text, seen])
	return {}


## Presses "Save here" of the row that shows the text.
func choose_slot(text: String) -> bool:
	if not expect_picker():
		return false
	var entry: Dictionary = picker_row(text)
	return not entry.is_empty() and await activate(entry["choose"], "Save here of %s" % text)


func focus_owner() -> Control:
	return menu.get_viewport().gui_get_focus_owner()


## The own slot of the session; "" without one.
func own_slot() -> String:
	var used: RefCounted = session()
	return "" if used == null else str(used.call("get_own_slot"))


func unsaved() -> bool:
	var used: RefCounted = session()
	return used != null and used.call("is_unsaved")


# --- autosave (#215) ------------------------------------------------------------------------


## The Autosaver of main; null (with a failed assert) while it is missing.
func autosaver() -> Node:
	var node: Node = main.get_node_or_null("Autosaver")
	if node == null or not node.has_method("step"):
		_fail("Main has no Autosaver with step()")
		return null
	return node


## The session of main; null (with a failed assert) while it is missing.
func session() -> RefCounted:
	if not main.has_method("get_session"):
		_fail("Main.get_session() is missing")
		return null
	return main.call("get_session")


## Steps the timer and ends the tick with finish_autosave(). False while the feature is missing.
func advance(seconds: float) -> bool:
	var timer: Node = autosaver()
	var used: RefCounted = session()
	if timer == null or used == null:
		return false
	timer.call("step", seconds)
	used.call("finish_autosave")
	await frames()
	return true


## One whole interval.
func autosave_now() -> bool:
	return await advance(300.0)


## Clicks with the pointer where the control is, so that anything lying over it gets the click.
func click_on(control: Control) -> void:
	s.click(control.get_global_rect().get_center())
	await frames()


# --- files ----------------------------------------------------------------------------------


func files() -> Array[String]:
	var result: Array[String] = []
	result.assign(Array(SaveFixtures.listing(folder)))
	return result


## The slot files that are not in `before`.
func new_files(before: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for file_name: String in files():
		if not before.has(file_name):
			result.append(file_name)
	return result


func stored_name(file_name: String) -> String:
	return str(SaveFixtures.read_json(folder.path_join(file_name)).get("name", "<no file>"))


## A folder with a file in it where the temporary file would go: the next write of it fails.
func block_write(file_name: String) -> void:
	var blocker: String = folder.path_join(file_name + ".tmp")
	SaveFixtures.write_text(blocker.path_join("keep.txt"), "x")
