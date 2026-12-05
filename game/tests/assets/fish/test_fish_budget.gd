extends GdUnitTestSuite
## #179 AC 9 and AC 28 (owner: technical-artist): the triangle budget of the Fish category is 800
## to 2,500 triangles for every species of the one table, and no species is declared a hero piece
## (the technical plan declares none), so 2,501 fails and names the species and the count.

const Api := preload("res://tests/helpers/fish_api.gd")
const Checks := preload("res://tests/helpers/fish_species_checks.gd")
const Proof := preload("res://tests/helpers/proof_fish_checks.gd")


func _triangle_mesh(triangles: int) -> ArrayMesh:
	var vertices: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for t: int in triangles:
		vertices.append(Vector3(t, 0.0, 0.0))
		vertices.append(Vector3(t, 1.0, 0.0))
		vertices.append(Vector3(t, 0.0, 1.0))
		indices.append_array(PackedInt32Array([3 * t, 3 * t + 1, 3 * t + 2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func test_ac09_every_model_stays_inside_800_to_2500_triangles_without_a_hero_declaration() -> void:
	for id: StringName in Api.IDS:
		var model: Checks.FishModel = Checks.open(id)
		(
			assert_str(model.problem)
			. override_failure_message("%s: %s" % [id, model.problem])
			. is_empty()
		)
		if not model.problem.is_empty():
			continue
		var count: int = Proof.triangle_count(model.mesh)
		(
			assert_int(count)
			. override_failure_message("%s: %d triangles, need 800 to 2500 (no hero)" % [id, count])
			. is_between(800, 2500)
		)
		model.release()


func test_ac09_edge_2501_triangles_fail_and_800_and_2500_pass() -> void:
	assert_int(Proof.budget_failures(_triangle_mesh(2500)).size()).is_equal(0)
	assert_int(Proof.budget_failures(_triangle_mesh(800)).size()).is_equal(0)
	var over: PackedStringArray = Proof.budget_failures(_triangle_mesh(2501))
	assert_int(over.size()).is_equal(1)
	assert_str(over[0]).contains("2501")
	assert_int(Proof.budget_failures(_triangle_mesh(799)).size()).is_equal(1)
