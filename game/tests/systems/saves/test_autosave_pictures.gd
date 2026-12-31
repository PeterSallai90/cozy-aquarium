# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #227, the picture of the autosave (ADR 0019 rules 9 and 10): D1, D4, D5 and when no picture is
## taken. Owner of the file group: developer.

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Pictures := preload("res://tests/helpers/save_picture_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const PNG := "autosave.png"

var _dir: String = ""
var _source: Pictures.Source = null
var _rig: Rig = null


func before_test() -> void:
	_dir = SaveFixtures.make_dir("autosave_pictures")
	_source = Pictures.Source.new()
	_rig = Rig.new()
	_rig.picture_source = _source.take


func after_test() -> void:
	if _rig.session != null:
		_rig.finish()
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


## A run with unsaved work and one written autosave; false while the feature is missing.
func _autosaved() -> bool:
	if not _rig.start(_dir):
		return false
	_rig.rename("Work")
	assert_str(_rig.tick()).is_equal("WRITTEN")
	return true


func _expect_gone() -> void:
	assert_bool(_rig.exists(Rig.AUTOSAVE)).is_false()
	assert_bool(_rig.exists(PNG)).is_false()


# --- D1 -------------------------------------------------------------------------------------


func test_d1_an_autosave_writes_a_picture_and_the_list_gives_it() -> void:
	if not _autosaved():
		return
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
	Pictures.expect_listed(_rig, Rig.AUTOSAVE, _source.colour)


func test_d1_the_next_autosave_replaces_the_picture() -> void:
	if not _autosaved():
		return
	Pictures.expect_listed(_rig, Rig.AUTOSAVE, _source.colour)
	_rig.rename("More work")
	assert_str(_rig.tick()).is_equal("WRITTEN")
	Pictures.expect_listed(_rig, Rig.AUTOSAVE, _source.colour)
	assert_array(_rig.files()).is_equal([Rig.AUTOSAVE, PNG].duplicate())


func test_d1_the_picture_is_taken_on_the_main_thread_when_the_tick_starts() -> void:
	if not _rig.start(_dir):
		return
	_rig.rename("Work")
	assert_bool(_rig.start_autosave()).is_true()
	assert_int(_source.calls).is_equal(1)
	assert_array(_source.threads).is_equal([OS.get_main_thread_id()])
	_rig.finish()
	assert_int(_source.calls).is_equal(1)


# --- no picture -----------------------------------------------------------------------------


func test_d1_a_refused_tick_takes_no_picture() -> void:
	if not _rig.start(_dir):
		return
	_rig.rename("Work")
	_rig.history.history_changed.connect(
		func(_can_undo: bool, _can_redo: bool) -> void: _rig.probe(), CONNECT_ONE_SHOT
	)
	_rig.rename("More work")
	assert_array(_rig.probed).is_equal([[false, false]])
	assert_int(_source.calls).is_equal(0)
	assert_bool(_rig.start_autosave()).is_true()
	assert_bool(_rig.start_autosave()).is_false()
	assert_int(_source.calls).is_equal(1)


func test_d1_no_picture_is_taken_while_a_leftover_is_unanswered() -> void:
	if not _autosaved():
		return
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
	var bytes: PackedByteArray = _rig.bytes(PNG)
	var next: Rig = Rig.new()
	next.picture_source = _source.take
	if not next.start(_dir):
		return
	assert_bool(next.leftover()).is_true()
	next.rename("Other work")
	next.tick()
	assert_int(_source.calls).is_equal(1)
	assert_bool(next.bytes(PNG) == bytes).is_true()


func test_d1_a_tick_on_a_saved_aquarium_writes_no_picture() -> void:
	if not _rig.start(_dir):
		return
	_rig.tick()
	assert_bool(_rig.exists(PNG)).is_false()
	assert_array(_rig.files()).is_empty()


# --- D4 -------------------------------------------------------------------------------------


func test_d4_a_picture_that_cannot_be_written_does_not_change_the_outcome() -> void:
	if not _autosaved():
		return
	Pictures.expect_listed(_rig, Rig.AUTOSAVE, _source.colour)
	_rig.rename("More work")
	_rig.block_write(PNG)
	assert_str(_rig.tick()).is_equal("WRITTEN")
	assert_str(_rig.stored_name(Rig.AUTOSAVE)).is_equal("More work")
	assert_bool(_rig.exists(PNG)).is_false()
	Pictures.expect_placeholder(_dir, Rig.AUTOSAVE)


func test_d4_an_autosave_without_a_picture_removes_the_old_one() -> void:
	if not _autosaved():
		return
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
	_source.gives = Pictures.Source.Gives.NOTHING
	_rig.rename("More work")
	assert_str(_rig.tick()).is_equal("WRITTEN")
	assert_bool(_rig.exists(PNG)).is_false()


func test_d4_an_autosave_that_fails_keeps_the_old_picture() -> void:
	if not _autosaved():
		return
	var old_colour: Color = _source.colour
	_rig.rename("More work")
	_rig.block_write(Rig.AUTOSAVE)
	assert_str(_rig.tick()).is_equal("FAILED")
	Pictures.expect_listed(_rig, Rig.AUTOSAVE, old_colour)


# --- D5 -------------------------------------------------------------------------------------


func test_d5_deleting_the_autosave_removes_its_picture_and_the_pictures_tmp() -> void:
	if not _autosaved():
		return
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
	SaveFixtures.write_text(_rig.path(PNG + ".tmp"), "half")
	assert_int(_rig.delete_slot(Rig.AUTOSAVE)).is_equal(OK)
	assert_array(_rig.files()).is_empty()


func test_d5_delete_removes_the_autosave_pictures_before_the_link_and_the_save_last() -> void:
	if not _rig.start(_dir):
		return
	_rig.rename("Saved")
	assert_bool(_rig.save_new().is_ok()).is_true()
	_rig.rename("Work")
	assert_str(_rig.tick()).is_equal("WRITTEN")
	for extra: String in [Rig.AUTOSAVE + ".tmp", PNG + ".tmp"]:
		SaveFixtures.write_text(_rig.path(extra), "half")
	_rig.removed.clear()
	assert_int(_rig.delete_slot(Rig.AUTOSAVE)).is_equal(OK)
	var order: Array[String] = _rig.removed
	assert_array(order).contains_exactly_in_any_order(
		[Rig.AUTOSAVE + ".tmp", PNG + ".tmp", PNG, Rig.LINK, Rig.AUTOSAVE]
	)
	if order.size() != 5:
		return
	assert_str(order.front()).is_equal(Rig.AUTOSAVE + ".tmp")
	assert_str(order.back()).is_equal(Rig.AUTOSAVE)
	assert_int(order.find(PNG)).is_less(order.find(Rig.LINK))
	assert_int(order.find(PNG + ".tmp")).is_less(order.find(Rig.LINK))


func test_d5_a_manual_save_that_drops_the_autosave_removes_its_picture() -> void:
	if not _autosaved():
		return
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
	assert_bool(_rig.save_new().is_ok()).is_true()
	_expect_gone()
	Pictures.expect_listed(_rig, _rig.own(), _source.colour)


func test_d5_a_load_that_drops_the_autosave_removes_its_picture() -> void:
	if not _rig.start(_dir):
		return
	_rig.rename("Saved")
	assert_bool(_rig.save_new().is_ok()).is_true()
	var slot: String = _rig.own()
	var slot_colour: Color = _source.colour
	_rig.rename("Work")
	assert_str(_rig.tick()).is_equal("WRITTEN")
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
	assert_bool(_rig.load_slot(slot).is_ok()).is_true()
	_expect_gone()
	Pictures.expect_listed(_rig, slot, slot_colour)


func test_d5_giving_the_changes_up_on_leaving_removes_the_picture() -> void:
	if not _autosaved():
		return
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
	_rig.leave(true)
	_expect_gone()


func test_d5_leaving_with_unsaved_work_keeps_the_picture() -> void:
	if not _autosaved():
		return
	_rig.leave()
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
