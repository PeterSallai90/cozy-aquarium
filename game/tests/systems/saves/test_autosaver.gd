# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #215: the Autosaver, the timer of the autosave (B1, B5, B7, B10). Time passes only through
## step(); a tick is ended with finish_autosave(), never by waiting.

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const AUTOSAVE := Rig.AUTOSAVE
const INTERVAL := 300.0

var _dir: String = ""
var _r: Rig = null


func before_test() -> void:
	_dir = SaveFixtures.make_dir("autosaver")
	_r = Rig.new()


func after_test() -> void:
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


func _start() -> bool:
	return _r.start(_dir) and _r.add_autosaver(self)


func _step_inside_a_signal() -> void:
	_r.autosaver.call("step", INTERVAL)
	_r.probed.append([_r.is_autosaving()])


func test_b01_the_interval_is_five_minutes() -> void:
	if not _start():
		return
	assert_float(Rig.interval()).is_equal(INTERVAL)


func test_b01_nothing_happens_before_five_minutes_and_the_autosave_is_written_at_five() -> void:
	if not _start():
		return
	_r.rename("Mine")
	assert_bool(_r.advance(INTERVAL - 1.0)).is_false()
	assert_bool(_r.exists(AUTOSAVE)).is_false()
	assert_bool(_r.advance(1.0)).is_true()
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Mine")


func test_b01_the_time_adds_up_over_many_steps() -> void:
	if not _start():
		return
	_r.rename("Mine")
	var started: int = 0
	for index: int in 299:
		started += int(_r.advance(1.0))
	assert_int(started).is_equal(0)
	assert_bool(_r.advance(1.0)).is_true()


func test_b01_the_game_loop_drives_the_timer() -> void:
	if not _start():
		return
	_r.rename("Mine")
	_r.autosaver.call("_process", INTERVAL)
	_r.finish()
	assert_bool(_r.exists(AUTOSAVE)).is_true()


func test_b01_the_next_autosave_is_five_minutes_after_the_last() -> void:
	if not _start():
		return
	_r.rename("First")
	_r.advance(INTERVAL)
	_r.rename("Second")
	assert_bool(_r.advance(INTERVAL - 1.0)).is_false()
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("First")
	assert_bool(_r.advance(1.0)).is_true()
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Second")


func test_b01_a_tick_that_finds_the_aquarium_saved_restarts_the_five_minutes() -> void:
	if not _start():
		return
	_r.advance(INTERVAL)
	assert_bool(_r.exists(AUTOSAVE)).is_false()
	_r.rename("Changed after a long saved time")
	assert_bool(_r.advance(INTERVAL - 1.0)).is_false()
	assert_bool(_r.exists(AUTOSAVE)).is_false()
	assert_bool(_r.advance(1.0)).is_true()
	assert_bool(_r.exists(AUTOSAVE)).is_true()


func test_b01_opening_an_aquarium_starts_the_five_minutes_again() -> void:
	if not _start():
		return
	Slots.write_slot(_dir, "other.json", "Other")
	_r.advance(200.0)
	_r.load_slot("other.json")
	_r.rename("Changed")
	assert_bool(_r.advance(INTERVAL - 1.0)).is_false()
	assert_bool(_r.advance(1.0)).is_true()


func test_b05_an_interval_that_ends_in_a_command_runs_as_soon_as_it_has_ended() -> void:
	if not _start():
		return
	_r.history.executed.connect(_step_inside_a_signal.unbind(1))
	_r.rename("Mine")
	assert_array(_r.probed).is_equal([[false]])
	assert_bool(_r.exists(AUTOSAVE)).is_false()
	assert_bool(_r.advance(0.0)).is_true()
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Mine")


func test_b05_an_interval_that_ends_in_a_load_runs_as_soon_as_it_has_ended() -> void:
	if not _start():
		return
	Slots.write_slot(_dir, "other.json", "Other")
	EventBus.aquarium_opened.connect(_step_inside_a_signal)
	_r.load_slot("other.json")
	EventBus.aquarium_opened.disconnect(_step_inside_a_signal)
	assert_array(_r.probed).is_equal([[false]])
	_r.rename("Changed")
	assert_bool(_r.advance(0.0)).is_true()
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Changed")


func test_b11_a_tick_fails_without_writing_until_the_leftover_is_answered() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	if not _start():
		return
	_r.rename("Mine")
	assert_bool(_r.advance(INTERVAL)).is_true()
	assert_int(_r.failed_count).is_equal(1)
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Recovered")
	_r.discard_leftover()
	_r.advance(INTERVAL)
	assert_int(_r.failed_count).is_equal(1)
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Mine")


func test_b07_every_failed_autosave_is_told_and_the_next_interval_tries_again() -> void:
	if not _start():
		return
	_r.rename("Mine")
	_r.block_write(AUTOSAVE)
	_r.advance(INTERVAL)
	assert_int(_r.failed_count).is_equal(1)
	assert_bool(_r.advance(INTERVAL - 1.0)).is_false()
	_r.advance(1.0)
	assert_int(_r.failed_count).is_equal(2)
	_r.unblock_write(AUTOSAVE)
	_r.advance(INTERVAL)
	assert_int(_r.failed_count).is_equal(2)
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Mine")


func test_b10_the_player_is_told_once_at_the_first_tick_that_wants_to_write() -> void:
	Slots.write_newer(_dir, AUTOSAVE)
	if not _start():
		return
	_r.advance(INTERVAL)
	assert_int(_r.blocked_count).is_equal(0)
	_r.rename("Mine")
	_r.advance(INTERVAL - 1.0)
	assert_int(_r.blocked_count).is_equal(0)
	_r.advance(1.0)
	assert_int(_r.blocked_count).is_equal(1)
	_r.advance(INTERVAL)
	assert_int(_r.blocked_count).is_equal(1)
	assert_int(_r.failed_count).is_equal(0)


func test_b10_the_note_does_not_come_again_in_the_same_run() -> void:
	Slots.write_newer(_dir, AUTOSAVE)
	if not _start():
		return
	_r.rename("Mine")
	_r.advance(INTERVAL)
	_r.delete_slot(AUTOSAVE)
	_r.advance(INTERVAL)
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Mine")
	Slots.write_newer(_dir, AUTOSAVE)
	_r.rename("More")
	_r.advance(INTERVAL)
	assert_int(_r.blocked_count).is_equal(1)


## The tick falls due before the new aquarium opens: opening it must not clear it.
func test_b05_a_tick_due_before_the_aquarium_opens_stays_due() -> void:
	if not _start():
		return
	Slots.write_slot(_dir, "other.json", "Other")
	_r.model.model_reset.connect(_step_inside_a_signal)
	_r.load_slot("other.json")
	_r.model.model_reset.disconnect(_step_inside_a_signal)
	assert_array(_r.probed).is_equal([[false]])
	_r.rename("Changed")
	assert_bool(_r.advance(0.0)).is_true()
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Changed")


func test_m1_an_unanswered_leftover_is_told_at_every_interval_while_unsaved() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	if not _start():
		return
	_r.advance(INTERVAL)
	_r.advance(INTERVAL)
	assert_int(_r.failed_count).is_equal(0)
	_r.rename("Mine")
	for count: int in [1, 2, 3]:
		_r.advance(INTERVAL)
		assert_int(_r.failed_count).is_equal(count)
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Recovered")
	assert_bool(_r.leftover()).is_true()


func test_m1_an_unreadable_autosave_is_told_at_every_interval() -> void:
	Slots.write_slot(_dir, AUTOSAVE, "Recovered")
	Rig.lock(_dir, AUTOSAVE)
	if not _start():
		return
	_r.rename("Mine")
	for count: int in [1, 2, 3]:
		_r.advance(INTERVAL)
		assert_int(_r.failed_count).is_equal(count)
	Rig.unlock(_dir, AUTOSAVE)
	assert_str(_r.stored_name(AUTOSAVE)).is_equal("Recovered")
