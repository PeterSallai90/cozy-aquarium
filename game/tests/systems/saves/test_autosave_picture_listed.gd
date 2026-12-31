extends GdUnitTestSuite
## #227, a list that ends a waiting tick (ADR 0019 rule 9): the listed picture is compared with the
## colour read after the list, because it is the list that asks the picture source.

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const Pictures := preload("res://tests/helpers/save_picture_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

const ANSWERED := Color(1.0, 1.0, 1.0)

var _dir: String = ""
var _source: Pictures.Source = null
var _done: Callable = Callable()
var _rig: Rig = null


func before_test() -> void:
	_dir = SaveFixtures.make_dir("autosave_picture_listed")
	_source = Pictures.Source.new()
	_done = Callable()
	_rig = Rig.new()
	_rig.picture_source = _source.take
	_rig.picture_request = _request


func after_test() -> void:
	if _rig.session != null:
		_rig.finish()
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


func _request(done: Callable) -> bool:
	_done = done
	return true


func _waiting() -> bool:
	if not _rig.start(_dir):
		return false
	_rig.rename("Work")
	return Pictures.check(_rig.start_autosave(), "the tick did not start")


func _expect_listed_from_source() -> void:
	var picture: Image = Pictures.listed(_rig, Rig.AUTOSAVE)
	assert_int(_source.calls).is_equal(1)
	Pictures.expect_image(picture, _source.colour, "listed autosave")
	assert_array(_rig.outcomes).is_equal(["WRITTEN"])


func test_d1_a_list_without_an_answer_takes_the_picture_at_once() -> void:
	if _waiting():
		_expect_listed_from_source()


func test_d4_a_list_after_a_null_answer_takes_the_picture_at_once() -> void:
	if not _waiting():
		return
	_done.call(null)
	_expect_listed_from_source()


func _take_while_the_answer_arrives() -> Image:
	var image: Image = _source.take()
	_done.call(Pictures.colour_image(ANSWERED))
	return image


func test_d4_an_answer_inside_the_fallback_of_a_list_loses_to_the_source() -> void:
	_rig.picture_source = _take_while_the_answer_arrives
	if _waiting():
		_expect_listed_from_source()
