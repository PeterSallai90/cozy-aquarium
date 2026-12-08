extends GdUnitTestSuite
## #179 AC 13 (owner: technical-artist for the materials and models): the shader bend of the four
## new species, long fins and barbels included, with the values of their own material. The shader
## is not changed (its bend saturates behind the body); the largest displacement of a vertex is the
## analytic peak of the CPU twin (fish_shader_twin.gd, the same bound test_fish_shader.gd samples).
## Bounds (body lengths): at swim_speed 0 the largest displacement is 0.005 to 0.03, at 1 it is
## 0.06 to 0.15, no vertex moves more than 0.15 at any speed up to 1.5, the front 20 percent of the
## body (z +0.3 to +0.5) moves at most 25 percent of the largest displacement, and the largest
## displacement is in the rear 40 percent. Test decision: a species that cannot meet a bound is
## reported by this test and goes to the architect (a shader change is an owner decision).

const Api := preload("res://tests/helpers/fish_api.gd")
const Checks := preload("res://tests/helpers/fish_species_checks.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")
const Twin := preload("res://tests/helpers/fish_shader_twin.gd")


func _number(material: ShaderMaterial, name_of: String, fallback: float) -> float:
	var value: Variant = material.get_shader_parameter(name_of)
	return fallback if value == null else float(value)


## {"largest", "front", "argmax_s"} over every vertex, fins and barbels included; empty when the
## model or the material is missing.
func _scan(id: StringName, speed: float) -> Dictionary:
	var model: Checks.FishModel = Checks.open(id)
	var path: String = "res://assets/fish/materials/%s.tres" % id
	var material: ShaderMaterial = null
	if ResourceLoader.exists(path):
		material = load(path) as ShaderMaterial
	assert_str(model.problem).override_failure_message("%s: %s" % [id, model.problem]).is_empty()
	assert_object(material).override_failure_message("%s is missing" % path).is_not_null()
	var result: Dictionary = {}
	if model.problem.is_empty() and material != null:
		var amp: float = _number(material, "swim_amplitude", 0.10)
		var scale: float = _number(material, "swim_speed_scale", 1.0)
		var largest: float = 0.0
		var front: float = 0.0
		var argmax_s: float = 0.0
		for point: Vector3 in Checks.all_points(model):
			var best: float = Twin.peak(point.z, speed, amp, scale)
			if Twin.s_of(point.z) <= 0.2:
				front = maxf(front, best)
			if best > largest:
				largest = best
				argmax_s = Twin.s_of(point.z)
		result = {"largest": largest, "front": front, "argmax_s": argmax_s}
	model.release()
	return result


func test_ac13_the_table_has_the_eleven_species_and_the_eight_new_ones_are_sampled() -> void:
	assert_int(Api.IDS.size()).override_failure_message("the table holds eleven species").is_equal(
		11
	)
	assert_int(Table.NEW.size()).is_equal(8)
	for id: StringName in Table.NEW:
		assert_bool(Api.IDS.has(id)).override_failure_message("%s is not sampled" % id).is_true()


func test_ac13_a_resting_new_species_still_breathes_0_005_to_0_03() -> void:
	for id: StringName in Table.NEW:
		var scan: Dictionary = _scan(id, 0.0)
		if scan.is_empty():
			continue
		(
			assert_float(float(scan["largest"]))
			. override_failure_message("%s speed 0: %.4f" % [id, scan["largest"]])
			. is_between(0.005, 0.03)
		)


func test_ac13_a_fast_new_species_moves_0_06_to_0_15_and_never_more_at_any_speed() -> void:
	for id: StringName in Table.NEW:
		var scan: Dictionary = _scan(id, 1.0)
		if scan.is_empty():
			continue
		(
			assert_float(float(scan["largest"]))
			. override_failure_message("%s speed 1: %.4f" % [id, scan["largest"]])
			. is_between(0.06, 0.15)
		)
		for speed: float in [0.25, 0.5, 0.75, 1.5]:
			var other: Dictionary = _scan(id, speed)
			(
				assert_float(float(other["largest"]))
				. override_failure_message("%s speed %.2f: %.4f" % [id, speed, other["largest"]])
				. is_less_equal(0.15)
			)


func test_ac13_the_front_stays_still_and_the_largest_bend_is_behind() -> void:
	for id: StringName in Table.NEW:
		for speed: float in [0.0, 1.0]:
			var scan: Dictionary = _scan(id, speed)
			if scan.is_empty():
				continue
			(
				assert_float(float(scan["front"]))
				. override_failure_message("%s speed %.0f: the front moves" % [id, speed])
				. is_less_equal(0.25 * float(scan["largest"]))
			)
		var fast: Dictionary = _scan(id, 1.0)
		if fast.is_empty():
			continue
		(
			assert_float(float(fast["argmax_s"]))
			. override_failure_message("%s: the largest bend is at s %.2f" % [id, fast["argmax_s"]])
			. is_greater_equal(0.6)
		)


func test_ac13_every_new_material_keeps_the_swim_values_in_their_ranges() -> void:
	for id: StringName in Table.NEW:
		var path: String = "res://assets/fish/materials/%s.tres" % id
		if not ResourceLoader.exists(path):
			assert_bool(false).override_failure_message("%s is missing" % path).is_true()
			continue
		var material: ShaderMaterial = load(path) as ShaderMaterial
		assert_float(_number(material, "swim_amplitude", -1.0)).is_between(0.06, 0.12)
		assert_float(_number(material, "swim_frequency", -1.0)).is_between(0.5, 2.5)
		assert_float(_number(material, "swim_speed_scale", -1.0)).is_equal_approx(1.0, 1e-6)
