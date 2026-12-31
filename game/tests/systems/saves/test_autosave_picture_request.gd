# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #227, the autosave does not wait for its picture (ADR 0019 Amendment 2 rule 9 and the
## architect's decision on the issue). "case N" is the tester's case N of that decision. Owner of
## the file group: developer. That the real readback does not block, and that minimising or closing
## the game right after a tick starts is clean, needs a renderer and is checked by hand.

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Pictures := preload("res://tests/helpers/save_picture_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const EngineOutput := preload("res://tests/helpers/engine_output.gd")

const PNG := "autosave.png"
const OTHER := "other.json"
## Colours the picture source never gives.
const ANSWERED := Color(1.0, 1.0, 1.0)
const LATE := Color(0.0, 0.0, 0.0)


## Stands for PictureTaker.request: keeps every `done` for the test to call.
class Request:
	extends RefCounted
	var accepts: bool = true
	var dones: Array[Callable] = []

	func take(done: Callable) -> bool:
		dones.append(done)
		return accepts

	## Calls the `done` of one request, the last one by default, with a picture of the colour.
	func answer(colour: Color, index: int = -1) -> void:
		var image: Image = Image.create(640, 360, false, Image.FORMAT_RGBA8)
		image.fill(colour)
		_call(image, index)

	func answer_nothing(index: int = -1) -> void:
		_call(null, index)

	## As the PictureTaker: a `done` that is no longer valid is not called.
	func _call(image: Image, index: int) -> void:
		if dones.is_empty():
			Pictures.check(false, "no picture was asked for")
		elif dones[index].is_valid():
			dones[index].call(image)


var _dir: String = ""
var _source: Pictures.Source = null
var _request: Request = null
var _rig: Rig = null


func before_test() -> void:
	_dir = SaveFixtures.make_dir("autosave_picture_request")
	_source = Pictures.Source.new()
	_request = Request.new()
	_rig = _new_rig()


func after_test() -> void:
	if _rig.session != null:
		_rig.finish()
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


func _new_rig() -> Rig:
	var rig: Rig = Rig.new()
	rig.picture_source = _source.take
	rig.picture_request = _request.take
	return rig


## Unsaved work and a tick that waits for its picture; false while the feature is missing.
func _waiting(aquarium_name: String = "Work") -> bool:
	if _rig.session == null and not _rig.start(_dir):
		return false
	_rig.rename(aquarium_name)
	return Pictures.check(_rig.start_autosave(), "the tick did not start")


func _poll(times: int = 1) -> void:
	for index: int in times:
		_rig.session.call("poll_autosave")


## Polls until the tick has ended.
func _run_out() -> void:
	for index: int in 1000:
		if not _rig.is_autosaving():
			return
		_poll()
		OS.delay_msec(5)
	Pictures.check(false, "the tick did not end")


## A late answer and some polls change no file, ask for nothing and print nothing.
func _expect_ignored(index: int = -1) -> void:
	var snapshot: Dictionary = Slots.snapshot(_dir)
	var calls: int = _source.calls
	var asked: int = _request.dones.size()
	var reported: int = _rig.outcomes.size()
	var seen: Dictionary = await EngineOutput.capture_all(
		func() -> void:
			_request.answer(LATE, index)
			_poll(40)
			_request.answer_nothing(index)
			_poll(40)
			OS.delay_msec(50)
	)
	assert_dict(seen).is_equal(Pictures.NO_ENGINE_OUTPUT)
	(
		assert_bool(Slots.snapshot(_dir) == snapshot)
		. override_failure_message("a file changed")
		. is_true()
	)
	assert_int(_source.calls).is_equal(calls)
	assert_int(_request.dones.size()).is_equal(asked)
	assert_int(_rig.outcomes.size()).is_equal(reported)


## The listed autosave has the picture of the source. Lists first: the list ends the waiting tick
## and asks the source, so the colour is only known after it.
func _expect_listed_from_source() -> void:
	var image: Image = Pictures.listed(_rig, Rig.AUTOSAVE)
	Pictures.expect_image(image, _source.colour, "listed %s" % Rig.AUTOSAVE)


# --- case 1: the answer ---------------------------------------------------------------------


func test_d1_case_1_nothing_is_written_before_the_answer() -> void:
	if not _waiting():
		return
	_poll(5)
	OS.delay_msec(100)
	assert_int(_request.dones.size()).is_equal(1)
	assert_array(_rig.files()).is_empty()
	assert_array(_rig.outcomes).is_empty()
	assert_int(_source.calls).is_equal(0)


func test_d1_case_1_after_the_answer_and_a_poll_the_autosave_has_that_picture() -> void:
	if not _waiting():
		return
	_request.answer(ANSWERED)
	assert_array(_rig.files()).override_failure_message("the answer is only stored").is_empty()
	_poll()
	_run_out()
	assert_array(_rig.outcomes).is_equal(["WRITTEN"])
	assert_str(_rig.stored_name(Rig.AUTOSAVE)).is_equal("Work")
	Pictures.expect_file(_dir, Rig.AUTOSAVE, ANSWERED)
	Pictures.expect_listed(_rig, Rig.AUTOSAVE, ANSWERED)
	assert_int(_source.calls).is_equal(0)


func test_d1_case_1_an_answer_after_the_job_started_is_ignored() -> void:
	if not _waiting():
		return
	_request.answer(ANSWERED)
	_poll()
	_request.answer(LATE)
	_run_out()
	Pictures.expect_file(_dir, Rig.AUTOSAVE, ANSWERED)
	await _expect_ignored()


func test_d1_case_1_the_next_tick_asks_again() -> void:
	if not _waiting():
		return
	_request.answer(ANSWERED)
	_run_out()
	if not _waiting("More work"):
		return
	assert_int(_request.dones.size()).is_equal(2)
	_request.answer(LATE)
	_run_out()
	Pictures.expect_file(_dir, Rig.AUTOSAVE, LATE)


# --- case 2 and 3: the waiting tick ---------------------------------------------------------


func test_d1_case_2_a_waiting_tick_is_running_and_a_second_one_is_refused() -> void:
	if not _waiting():
		return
	assert_bool(_rig.is_autosaving()).is_true()
	assert_bool(_rig.start_autosave()).is_false()
	_poll()
	assert_bool(_rig.is_autosaving()).is_true()
	assert_bool(_rig.start_autosave()).is_false()
	assert_int(_request.dones.size()).is_equal(1)
	assert_int(_source.calls).is_equal(0)


func test_d1_case_3_a_change_made_while_waiting_is_not_in_this_autosave() -> void:
	if not _waiting():
		return
	_rig.rename("Changed while waiting")
	_request.answer(ANSWERED)
	_run_out()
	assert_str(_rig.stored_name(Rig.AUTOSAVE)).is_equal("Work")
	assert_str(_rig.tick()).is_equal("WRITTEN")
	assert_str(_rig.stored_name(Rig.AUTOSAVE)).is_equal("Changed while waiting")


# --- case 4 and 5: the fallback -------------------------------------------------------------


func test_d4_case_4_a_refused_request_takes_the_picture_at_once() -> void:
	_request.accepts = false
	if not _waiting():
		return
	assert_int(_source.calls).is_equal(1)
	_run_out()
	assert_array(_rig.outcomes).is_equal(["WRITTEN"])
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
	assert_int(_source.calls).is_equal(1)
	await _expect_ignored()


func test_d4_case_4_an_answer_without_a_picture_takes_it_at_the_next_poll() -> void:
	if not _waiting():
		return
	_request.answer_nothing()
	_poll()
	assert_int(_source.calls).is_equal(1)
	_run_out()
	assert_array(_rig.outcomes).is_equal(["WRITTEN"])
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
	assert_int(_source.calls).is_equal(1)


## "After 30 polls": not before the 30th, and at the latest at the 31st.
func test_d4_case_5_without_an_answer_the_picture_is_taken_after_30_polls() -> void:
	if not _waiting():
		return
	_poll(29)
	assert_int(_source.calls).is_equal(0)
	assert_array(_rig.files()).is_empty()
	_poll(2)
	assert_int(_source.calls).is_equal(1)
	_run_out()
	assert_array(_rig.outcomes).is_equal(["WRITTEN"])
	assert_str(_rig.stored_name(Rig.AUTOSAVE)).is_equal("Work")
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
	await _expect_ignored()


func test_d4_case_5_the_30_polls_are_counted_anew_for_each_tick() -> void:
	if not _waiting():
		return
	_poll(31)
	_run_out()
	if not _waiting("More work"):
		return
	_poll(29)
	assert_int(_source.calls).is_equal(1)
	assert_str(_rig.stored_name(Rig.AUTOSAVE)).is_equal("Work")


func test_d4_case_5_a_late_answer_of_an_earlier_tick_is_ignored_by_the_next_one() -> void:
	if not _waiting():
		return
	_poll(31)
	_run_out()
	if not _waiting("More work"):
		return
	_request.answer(LATE, 0)
	_poll()
	OS.delay_msec(100)
	assert_bool(_rig.is_autosaving()).is_true()
	assert_str(_rig.stored_name(Rig.AUTOSAVE)).is_equal("Work")
	_request.answer(ANSWERED, 1)
	_run_out()
	assert_str(_rig.stored_name(Rig.AUTOSAVE)).is_equal("More work")
	Pictures.expect_file(_dir, Rig.AUTOSAVE, ANSWERED)


# --- case 6: a player action ends the tick --------------------------------------------------


func test_d1_case_6_a_list_while_waiting_ends_the_tick_with_a_picture() -> void:
	if not _waiting():
		return
	_expect_listed_from_source()
	assert_bool(_rig.is_autosaving()).is_false()
	assert_array(_rig.outcomes).is_equal(["WRITTEN"])
	assert_int(_source.calls).is_equal(1)
	await _expect_ignored()


func test_d5_case_6_a_manual_save_while_waiting_ends_the_tick_first() -> void:
	if not _waiting():
		return
	assert_bool(_rig.save_new().is_ok()).is_true()
	assert_array(_rig.outcomes).is_equal(["WRITTEN"])
	# One for the autosave that had to end, one for the manual save.
	assert_int(_source.calls).is_equal(2)
	assert_array(_rig.files()).is_equal([_rig.own(), Pictures.png_name(_rig.own())].duplicate())
	Pictures.expect_file(_dir, _rig.own(), _source.colour)
	await _expect_ignored()


func test_d5_case_6_a_load_while_waiting_ends_the_tick_first() -> void:
	Slots.write_slot(_dir, OTHER, "Other")
	if not _waiting():
		return
	assert_bool(_rig.load_slot(OTHER).is_ok()).is_true()
	assert_array(_rig.outcomes).is_equal(["WRITTEN"])
	assert_int(_source.calls).is_equal(1)
	assert_array(_rig.files()).is_equal([OTHER])
	await _expect_ignored()


func test_d1_case_6_loading_the_autosave_while_waiting_opens_the_waiting_work() -> void:
	if not _waiting():
		return
	assert_bool(_rig.load_slot(Rig.AUTOSAVE).is_ok()).is_true()
	assert_str(_rig.model.get_aquarium_name()).is_equal("Work")
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
	await _expect_ignored()


func test_d5_case_6_a_delete_while_waiting_leaves_no_autosave_behind() -> void:
	if not _waiting():
		return
	assert_int(_rig.delete_slot(Rig.AUTOSAVE)).is_equal(OK)
	assert_array(_rig.outcomes).is_equal(["WRITTEN"])
	assert_array(_rig.files()).is_empty()
	await _expect_ignored()
	assert_array(_rig.files()).is_empty()


func test_d1_case_6_leaving_while_waiting_keeps_the_autosave_with_a_picture() -> void:
	if not _waiting():
		return
	_rig.leave()
	assert_str(_rig.stored_name(Rig.AUTOSAVE)).is_equal("Work")
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
	await _expect_ignored()


func test_d5_case_6_giving_up_while_waiting_leaves_no_autosave_behind() -> void:
	if not _waiting():
		return
	_rig.leave(true)
	assert_int(_source.calls).is_equal(1)
	assert_array(_rig.files()).is_empty()
	await _expect_ignored()


# --- case 7: nothing is asked ---------------------------------------------------------------


func test_d1_case_7_nothing_is_asked_while_a_leftover_is_unanswered() -> void:
	if not _waiting():
		return
	_request.answer(ANSWERED)
	_run_out()
	var next: Rig = _new_rig()
	if not next.start(_dir):
		return
	assert_bool(next.leftover()).is_true()
	next.rename("Other work")
	assert_bool(next.start_autosave()).is_true()
	# The job starts at once: it ends without any poll count or picture.
	next.finish()
	assert_int(_request.dones.size()).is_equal(1)
	assert_int(_source.calls).is_equal(0)
	assert_str(next.stored_name(Rig.AUTOSAVE)).is_equal("Work")


func test_d1_case_7_a_tick_refused_while_the_history_is_busy_asks_for_nothing() -> void:
	if not _rig.start(_dir):
		return
	_rig.history.executed.connect(_rig.probe.unbind(1))
	_rig.rename("Work")
	assert_array(_rig.probed).is_equal([[false, false]])
	assert_int(_request.dones.size()).is_equal(0)
	assert_int(_source.calls).is_equal(0)


func test_d1_case_7_a_tick_refused_during_a_load_asks_for_nothing() -> void:
	Slots.write_slot(_dir, OTHER, "Other")
	if not _rig.start(_dir):
		return
	_rig.rename("Work")
	_rig.model.model_reset.connect(_rig.probe)
	assert_bool(_rig.load_slot(OTHER).is_ok()).is_true()
	_rig.model.model_reset.disconnect(_rig.probe)
	assert_array(_rig.probed).is_equal([[false, false]])
	assert_int(_request.dones.size()).is_equal(0)


# --- case 8: the end of the game ------------------------------------------------------------


func test_d4_case_8_shutdown_while_waiting_writes_the_autosave_without_a_picture() -> void:
	if not _waiting():
		return
	_request.answer(ANSWERED)
	_run_out()
	if not _waiting("More work"):
		return
	_rig.outcomes.clear()
	_rig.session.call("shutdown")
	assert_bool(_rig.is_autosaving()).is_false()
	assert_str(_rig.stored_name(Rig.AUTOSAVE)).is_equal("More work")
	# No picture, so the old one goes (ADR 0018 rule 18), and nobody is told.
	assert_bool(_rig.exists(PNG)).is_false()
	assert_int(_source.calls).is_equal(0)
	assert_array(_rig.outcomes).is_empty()
	await _expect_ignored()


# --- a stored answer (ADR 0019 rule 9) ------------------------------------------------------


func test_d1_a_stored_picture_is_used_when_a_list_ends_the_tick() -> void:
	if not _waiting():
		return
	_request.answer(ANSWERED)
	Pictures.expect_listed(_rig, Rig.AUTOSAVE, ANSWERED)
	assert_array(_rig.outcomes).is_equal(["WRITTEN"])
	assert_int(_source.calls).is_equal(0)
	await _expect_ignored()


func test_d1_a_stored_picture_is_used_when_leaving_ends_the_tick() -> void:
	if not _waiting():
		return
	_request.answer(ANSWERED)
	_rig.leave()
	assert_str(_rig.stored_name(Rig.AUTOSAVE)).is_equal("Work")
	Pictures.expect_file(_dir, Rig.AUTOSAVE, ANSWERED)
	assert_int(_source.calls).is_equal(0)
	await _expect_ignored()


func test_d1_a_stored_picture_is_used_by_shutdown() -> void:
	if not _waiting():
		return
	_request.answer(ANSWERED)
	_rig.session.call("shutdown")
	assert_str(_rig.stored_name(Rig.AUTOSAVE)).is_equal("Work")
	Pictures.expect_file(_dir, Rig.AUTOSAVE, ANSWERED)
	assert_int(_source.calls).is_equal(0)
	assert_array(_rig.outcomes).is_empty()
	await _expect_ignored()


func test_d4_a_stored_null_answer_and_a_list_ask_the_picture_source_once() -> void:
	if not _waiting():
		return
	_request.answer_nothing()
	_expect_listed_from_source()
	assert_array(_rig.outcomes).is_equal(["WRITTEN"])
	assert_int(_source.calls).is_equal(1)
	await _expect_ignored()


func test_d4_a_stored_null_answer_and_shutdown_write_no_picture() -> void:
	if not _waiting():
		return
	_request.answer_nothing()
	_rig.session.call("shutdown")
	assert_str(_rig.stored_name(Rig.AUTOSAVE)).is_equal("Work")
	assert_bool(_rig.exists(PNG)).is_false()
	assert_int(_source.calls).is_equal(0)
	await _expect_ignored()


# --- an answer that arrives while the picture is being taken --------------------------------


## The picture source of a PictureTaker whose pending request finishes inside take().
func _take_while_the_answer_arrives() -> Image:
	var image: Image = _source.take()
	_request.answer(ANSWERED)
	return image


func test_d4_an_answer_inside_the_fallback_of_an_action_loses_to_the_source() -> void:
	_rig.picture_source = _take_while_the_answer_arrives
	if not _waiting():
		return
	_expect_listed_from_source()
	_poll(40)
	assert_array(_rig.outcomes).is_equal(["WRITTEN"])
	assert_int(_source.calls).is_equal(1)
	assert_bool(_rig.is_autosaving()).is_false()


func test_d4_an_answer_inside_the_fallback_after_the_polls_loses_to_the_source() -> void:
	_rig.picture_source = _take_while_the_answer_arrives
	if not _waiting():
		return
	_poll(31)
	_run_out()
	_poll(40)
	Pictures.expect_file(_dir, Rig.AUTOSAVE, _source.colour)
	assert_array(_rig.outcomes).is_equal(["WRITTEN"])
	assert_int(_source.calls).is_equal(1)
