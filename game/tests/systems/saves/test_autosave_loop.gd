extends GdUnitTestSuite
## #215: a running game picks up the worker's result by itself, without finish_autosave(), and
## shutdown() leaves no tick behind.

const Rig := preload("res://tests/helpers/autosave_rig.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")

## Frames to wait for the worker at most; far more than a tick needs.
const MAX_FRAMES := 3000

var _dir: String = ""
var _r: Rig = null


func before_test() -> void:
	_dir = SaveFixtures.make_dir("autosave_loop")
	_r = Rig.new()


func after_test() -> void:
	SaveFixtures.remove_dir(_dir)
	SaveFixtures.remove_root_if_empty()


func test_the_processing_of_the_autosaver_picks_up_the_result() -> void:
	if not (_r.start(_dir) and _r.add_autosaver(self)):
		return
	_r.rename("Mine")
	_r.autosaver.set_process(true)
	_r.autosaver.call("step", Rig.interval())
	assert_bool(_r.is_autosaving()).is_true()
	var frames: int = 0
	while _r.is_autosaving() and frames < MAX_FRAMES:
		frames += 1
		await get_tree().create_timer(0.005).timeout
	assert_bool(_r.is_autosaving()).is_false()
	assert_array(_r.outcomes).is_equal(["WRITTEN"])
	assert_str(_r.stored_name(Rig.AUTOSAVE)).is_equal("Mine")


func test_shutdown_ends_a_running_tick_and_tells_nobody() -> void:
	if not _r.start(_dir):
		return
	_r.rename("Mine")
	assert_bool(_r.start_autosave()).is_true()
	_r.session.call("shutdown")
	assert_bool(_r.is_autosaving()).is_false()
	assert_array(_r.outcomes).is_empty()
	assert_str(_r.stored_name(Rig.AUTOSAVE)).is_equal("Mine")
