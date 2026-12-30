# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #241 in the real main scene: the replace question (F7), a confirmed replace (F8), a damaged
## slot (F10), a file that changed while the question was open (F11) and a failed replace (F12).

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const AUTOSAVE := Rig.AUTOSAVE
const OWN := "own.json"
const OTHER := "other.json"

var _saved_locale: String = ""
var _language_state: Dictionary = {}
var _dir: String = ""
var _m: Menu = null


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("save_replace_lang")
	_dir = SaveFixtures.make_dir("save_replace")
	_m = Menu.new()


func after_test() -> void:
	_m.close()
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


## Main with "Mine" loaded (the own slot) beside "Other"; then changed to "Changed".
func _open_with_own() -> bool:
	Slots.write_slot(_dir, OWN, "Mine", Slots.STAMP)
	Slots.write_slot(_dir, OTHER, "Other", Slots.OLDER)
	if not await _m.open(self, _dir):
		return false
	await _m.open_list()
	await _m.press_load("Mine")
	await _m.rename("Changed")
	return _m.own_slot() == OWN


## The replace question about the row that shows `text`.
func _ask(text: String = "Other") -> bool:
	if not await _m.open_picker() or not await _m.choose_slot(text):
		return false
	var open: bool = _m.dialog_open()
	assert_bool(open).override_failure_message("no replace question").is_true()
	return open


func _bytes(file_name: String) -> PackedByteArray:
	return SaveFixtures.read_bytes(_dir.path_join(file_name))


func _translated(key: String) -> String:
	return Menu.translated(key)


func _date(stamp: String) -> String:
	return Localization.local_format().format_datetime(stamp)


func _dialog_text() -> String:
	return "\n".join(PackedStringArray(Menu.texts(_m.dialog())))


## The body of the question as the issue words it. The date goes in first, so that a name that
## looks like a placeholder stays as it is.
func _body(shown_name: String, date: String) -> String:
	return _translated("save.replace.body").format({"date": date}).format({"name": shown_name})


func _assert_question(body: String) -> void:
	var text: String = _dialog_text()
	assert_str(text).contains(_translated("save.replace.title"))
	assert_str(text).contains(body)
	assert_array(_m.dialog_buttons()).contains_exactly_in_any_order(
		[_translated("save.replace.confirm"), _translated("save.replace.cancel")]
	)
	var focused: Button = _m.focus_owner() as Button
	assert_object(focused).is_not_null()
	if focused != null:
		assert_str(Menu.shown(focused)).is_equal(_translated("save.replace.cancel"))


func _assert_focus_on_row(text: String) -> void:
	var entry: Dictionary = _m.picker_row(text)
	if not entry.is_empty():
		assert_object(_m.focus_owner()).is_same(entry["choose"])


# --- F7: the question ---------------------------------------------------------------------------


func test_f07_another_slot_asks_with_its_name_and_date_and_writes_nothing_yet() -> void:
	if not await _open_with_own():
		return
	var files: Dictionary = Slots.snapshot(_dir)
	if not await _ask():
		return
	_assert_question(_body("Other", _date(Slots.OLDER)))
	assert_str(_dialog_text()).contains("Other").contains(_date(Slots.OLDER))
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func _assert_cancel_changes_nothing(use_esc: bool) -> void:
	if not await _open_with_own():
		return
	var files: Dictionary = Slots.snapshot(_dir)
	if not await _ask():
		return
	if use_esc:
		await _m.esc()
	else:
		await _m.answer("save.replace.cancel")
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.picker_open()).is_true()
	_assert_focus_on_row("Other")
	assert_str(_m.own_slot()).is_equal(OWN)
	assert_bool(_m.unsaved()).is_true()
	assert_int(_m.s.history.get_undo_count()).is_equal(1)
	assert_bool(_m.shows("save.status.saved")).is_false()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)


func test_f07_cancel_changes_nothing_and_returns_to_the_row() -> void:
	await _assert_cancel_changes_nothing(false)


func test_f07_esc_is_cancel() -> void:
	await _assert_cancel_changes_nothing(true)


func test_f07_the_focus_stays_in_the_question() -> void:
	if not await _open_with_own() or not await _ask():
		return
	for index: int in 4:
		_m.s.tap(KEY_TAB)
		await _m.frames()
		var owner_control: Control = _m.focus_owner()
		assert_bool(owner_control != null and _m.dialog().is_ancestor_of(owner_control)).is_true()


## A slot written by `write` is the only one; returns the text of the question about it.
func _question_about(aquarium_name: String, row_text: String) -> String:
	Slots.write_slot(_dir, OTHER, aquarium_name, Slots.OLDER)
	if not await _m.open(self, _dir):
		return ""
	if not await _ask(row_text):
		return ""
	return _dialog_text()


func test_f07_a_slot_without_a_date_is_asked_about_with_the_unknown_date() -> void:
	Slots.write_undated(_dir, OTHER)
	if not await _m.open(self, _dir):
		return
	if not await _ask(_translated("datetime.unknown")):
		return
	_assert_question(_body(_translated("save.default_name"), _translated("datetime.unknown")))


func test_f07_an_unnamed_slot_is_asked_about_with_the_default_label() -> void:
	var text: String = await _question_about("", _date(Slots.OLDER))
	if text.is_empty():
		return
	assert_str(text).contains(_body(_translated("save.default_name"), _date(Slots.OLDER)))


func test_f07_a_name_that_looks_like_the_date_placeholder_shows_as_typed() -> void:
	var text: String = await _question_about("{date}", "{date}")
	if text.is_empty():
		return
	assert_str(text).contains(_body("{date}", _date(Slots.OLDER)))
	assert_int(text.count(_date(Slots.OLDER))).is_equal(1)
	assert_int(text.count("{date}")).is_equal(1)


func test_f07_a_name_of_the_longest_length_is_not_cut() -> void:
	var longest: String = "A".repeat(NameRules.MAX_LENGTH)
	var text: String = await _question_about(longest, "AAAA")
	if text.is_empty():
		return
	assert_str(text).contains(_body(longest, _date(Slots.OLDER)))
	assert_str(text).not_contains("…")


func test_f07_a_very_long_name_is_cut_and_the_buttons_stay_on_screen() -> void:
	var text: String = await _question_about("A".repeat(5000), "AAAA")
	if text.is_empty():
		return
	var cut: String = "A".repeat(NameRules.MAX_LENGTH) + "…"
	assert_str(text).contains(_body(cut, _date(Slots.OLDER)))
	assert_str(text).not_contains("A".repeat(NameRules.MAX_LENGTH + 1))
	var window: Rect2 = Rect2(Vector2.ZERO, Vector2(get_tree().root.size))
	for key: String in ["save.replace.confirm", "save.replace.cancel"]:
		var found: Array[Button] = Menu.buttons(_m.dialog(), key)
		assert_int(found.size()).is_equal(1)
		if found.size() == 1:
			assert_bool(window.encloses(found[0].get_global_rect())).is_true()


func test_f07_the_question_follows_a_language_change() -> void:
	if not await _open_with_own() or not await _ask():
		return
	await Ui.set_language(self, "hu")
	var hungarian: String = "„Other” (%s) felülíródik. Ez nem vonható vissza." % _date(Slots.OLDER)
	assert_str(_dialog_text()).contains("Felülírod ezt a mentést?").contains(hungarian)
	assert_array(_m.dialog_buttons()).contains_exactly_in_any_order(["Felülírás", "Mégse"])
	await Ui.set_language(self, "en")
	var english: String = (
		'"Other" (%s) will be replaced. This cannot be undone.' % _date(Slots.OLDER)
	)
	assert_str(_dialog_text()).contains("Replace this save?").contains(english)


# --- F8: a confirmed replace --------------------------------------------------------------------


func test_f08_replace_writes_that_slot_and_it_becomes_the_own_slot() -> void:
	if not await _open_with_own():
		return
	var former: PackedByteArray = _bytes(OWN)
	var names: Array[String] = _m.files()
	if not await _ask():
		return
	await _m.answer("save.replace.confirm")
	assert_str(_m.stored_name(OTHER)).is_equal("Changed")
	assert_str(_m.own_slot()).is_equal(OTHER)
	assert_bool(_m.unsaved()).is_false()
	assert_bool(_bytes(OWN) == former).is_true()
	assert_array(_m.files()).is_equal(names)
	assert_int(_m.s.history.get_undo_count()).is_equal(1)
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.picker_open()).is_false()
	assert_bool(_m.menu_open()).is_true()
	assert_bool(_m.notice_shows("save.status.saved")).is_true()
	assert_object(_m.focus_owner()).is_same(_m.menu_entry("menu.game.save_as"))
	await _m.rename("Later")
	await _m.choose("menu.game.save")
	assert_bool(_m.picker_open()).is_false()
	assert_str(_m.stored_name(OTHER)).is_equal("Later")
	assert_bool(_bytes(OWN) == former).is_true()


func test_f08_replace_from_save_returns_the_focus_to_save() -> void:
	Slots.write_slot(_dir, OTHER, "Other", Slots.OLDER)
	if not await _m.open(self, _dir):
		return
	await _m.rename("Mine")
	if not await _m.open_picker("menu.game.save") or not await _m.choose_slot("Other"):
		return
	await _m.answer("save.replace.confirm")
	assert_str(_m.stored_name(OTHER)).is_equal("Mine")
	assert_object(_m.focus_owner()).is_same(_m.menu_entry("menu.game.save"))


func test_f08_replace_deletes_the_autosave_that_holds_the_open_aquarium() -> void:
	if not await _open_with_own():
		return
	await _m.autosave_now()
	assert_array(_m.files()).contains([AUTOSAVE])
	if not await _ask():
		return
	await _m.answer("save.replace.confirm")
	assert_array(_m.files()).not_contains([AUTOSAVE])


func test_f08_replace_keeps_a_leftover_from_an_earlier_run() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered", Slots.NEWER)
	Slots.write_slot(_dir, OTHER, "Other", Slots.OLDER)
	if not await _m.open(self, _dir):
		return
	var bytes: PackedByteArray = _bytes(AUTOSAVE)
	await _m.rename("Mine")
	if not await _ask():
		return
	await _m.answer("save.replace.confirm")
	assert_str(_m.stored_name(OTHER)).is_equal("Mine")
	assert_bool(_bytes(AUTOSAVE) == bytes).is_true()


# --- F10: a damaged slot ------------------------------------------------------------------------


func test_f10_a_damaged_slot_asks_with_the_damaged_body_and_replace_writes_it() -> void:
	Slots.write_damaged(_dir, OTHER)
	if not await _m.open(self, _dir):
		return
	await _m.rename("Mine")
	if not await _ask(_translated("save.error.damaged")):
		return
	_assert_question(_translated("save.replace.body_damaged"))
	await _m.answer("save.replace.confirm")
	assert_str(_m.stored_name(OTHER)).is_equal("Mine")
	assert_str(_m.own_slot()).is_equal(OTHER)


# --- F11: the file changed while the question was open ------------------------------------------


func test_f11_a_slot_that_became_newer_is_not_written_and_the_list_is_rebuilt() -> void:
	if not await _open_with_own() or not await _ask():
		return
	Slots.write_newer(_dir, OTHER)
	var bytes: PackedByteArray = _bytes(OTHER)
	await _m.answer("save.replace.confirm")
	assert_bool(_bytes(OTHER) == bytes).is_true()
	assert_bool(_m.notice_shows("save.error.newer_version")).is_true()
	assert_bool(_m.picker_open()).is_true()
	assert_str(_m.own_slot()).is_equal(OWN)
	assert_bool(_m.unsaved()).is_true()
	var entry: Dictionary = _m.picker_row(_translated("save.error.newer_version"))
	if not entry.is_empty():
		assert_bool((entry["choose"] as Button).disabled).is_true()


func test_f11_a_slot_that_became_unreadable_is_not_written() -> void:
	if not await _open_with_own() or not await _ask():
		return
	var bytes: PackedByteArray = _bytes(OTHER)
	Rig.lock(_dir, OTHER)
	await _m.answer("save.replace.confirm")
	assert_bool(_m.notice_shows("save.error.not_found")).is_true()
	assert_bool(_m.picker_open()).is_true()
	assert_str(_m.own_slot()).is_equal(OWN)
	assert_bool(_m.unsaved()).is_true()
	# Rebuilt: a folder is not listed.
	assert_int(_m.picker_rows().size()).is_equal(1)
	Rig.unlock(_dir, OTHER)
	assert_bool(_bytes(OTHER) == bytes).is_true()


func test_f11_a_deleted_slot_is_not_made_again_and_the_list_is_rebuilt() -> void:
	if not await _open_with_own() or not await _ask():
		return
	var former: PackedByteArray = _bytes(OWN)
	DirAccess.remove_absolute(_dir.path_join(OTHER))
	await _m.answer("save.replace.confirm")
	assert_array(_m.files()).is_equal([OWN])
	assert_bool(_bytes(OWN) == former).is_true()
	assert_bool(_m.notice_shows("save.error.not_found")).is_true()
	assert_bool(_m.picker_open()).is_true()
	assert_int(_m.picker_rows().size()).is_equal(1)
	assert_str(_m.own_slot()).is_equal(OWN)
	assert_bool(_m.unsaved()).is_true()


func test_f11_a_slot_that_became_damaged_is_written() -> void:
	if not await _open_with_own() or not await _ask():
		return
	Slots.write_damaged(_dir, OTHER)
	await _m.answer("save.replace.confirm")
	assert_str(_m.stored_name(OTHER)).is_equal("Changed")
	assert_str(_m.own_slot()).is_equal(OTHER)
	assert_bool(_m.picker_open()).is_false()


## After the refused replace of a damaged save that loads again; then the player asks again.
func _assert_loads_again() -> void:
	var bytes: PackedByteArray = _bytes(OTHER)
	await _m.answer("save.replace.confirm")
	assert_bool(_bytes(OTHER) == bytes).is_true()
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.picker_open()).is_true()
	assert_bool(_m.is_shown("SaveNotice")).is_false()
	assert_str(_m.own_slot()).is_equal("")
	assert_bool(_m.unsaved()).is_true()
	var entry: Dictionary = _m.picker_row("Restored")
	if entry.is_empty():
		return
	assert_bool(_m.has_text(entry["row"], _date(Slots.OLDER))).is_true()
	assert_bool(_m.has_text(entry["row"], _translated("save.error.damaged"))).is_false()
	assert_object(_m.focus_owner()).is_same(entry["choose"])
	if not await _m.choose_slot("Restored"):
		return
	_assert_question(_body("Restored", _date(Slots.OLDER)))
	await _m.answer("save.replace.confirm")
	assert_str(_m.stored_name(OTHER)).is_equal("Mine")


func test_f11_a_damaged_save_that_loads_again_is_not_written_and_is_asked_by_name() -> void:
	Slots.write_damaged(_dir, OTHER)
	if not await _m.open(self, _dir):
		return
	await _m.rename("Mine")
	if not await _ask(_translated("save.error.damaged")):
		return
	Slots.write_slot(_dir, OTHER, "Restored", Slots.OLDER)
	await _assert_loads_again()


## The list cache goes by size and whole-second time; here both stay.
func test_f11_a_restored_save_of_the_same_size_does_not_show_as_damaged() -> void:
	var path: String = Slots.write_slot(_dir, OTHER, "Restored", Slots.OLDER)
	var good: PackedByteArray = SaveFixtures.read_bytes(path)
	var damaged: PackedByteArray = good.duplicate()
	damaged[damaged.rfind("}".unicode_at(0))] = " ".unicode_at(0)
	if not await _m.open(self, _dir):
		return
	await _m.rename("Mine")
	var listed_time: int = -1
	# Both writes have to fall into one second; try again when they did not.
	for attempt: int in 5:
		while fmod(Time.get_unix_time_from_system(), 1.0) > 0.1:
			OS.delay_msec(10)
		SaveFixtures.write_bytes(path, damaged)
		listed_time = FileAccess.get_modified_time(path)
		if not await _ask(_translated("save.error.damaged")):
			return
		SaveFixtures.write_bytes(path, good)
		if FileAccess.get_modified_time(path) == listed_time:
			break
		# Closes the question and the picker; a changed time makes the next list read the file.
		await _m.esc()
		await _m.esc()
		OS.delay_msec(1100)
	assert_int(FileAccess.get_modified_time(path)).is_equal(listed_time)
	await _assert_loads_again()


# --- F12: a failed replace ----------------------------------------------------------------------


func test_f12_a_failed_replace_shows_the_error_and_the_picker_stays() -> void:
	if not await _open_with_own():
		return
	await _m.autosave_now()
	var files: Dictionary = Slots.snapshot(_dir)
	if not await _ask():
		return
	_m.block_write(OTHER)
	await _m.answer("save.replace.confirm")
	assert_bool(_m.notice_shows("save.error.write_failed")).is_true()
	assert_bool(_m.shows("save.status.saved")).is_false()
	assert_bool(_m.dialog_open()).is_false()
	assert_bool(_m.picker_open()).is_true()
	assert_str(_m.own_slot()).is_equal(OWN)
	assert_bool(_m.unsaved()).is_true()
	assert_dict(Slots.snapshot(_dir)).is_equal(files)
