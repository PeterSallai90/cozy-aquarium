extends GdUnitTestSuite
## #179 AC 9, the atlas cell rule (owner: technical-artist for the models): every UV2 triangle of a
## species model sits at the centre of one of the 4 cells of its own atlas row or of the shared eye
## cell (ADR 0013 rule 13); the three UV2 corners are equal within 1e-6, body and fin use
## different cells. The rule is checked on synthetic meshes here, and on the committed models in
## test_fish_models.gd. The old 4 x 4 grid check stays for the proof fish only.

const Api := preload("res://tests/helpers/fish_api.gd")
const Checks := preload("res://tests/helpers/fish_species_checks.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")


## A FishModel of a species with one triangle per entry of `body_cells` and `fin_cells`; each entry
## is the three UV2 corners of that triangle.
func _synthetic_model(id: StringName, body_cells: Array, fin_cells: Array) -> Checks.FishModel:
	var model: Checks.FishModel = Checks.FishModel.new()
	model.id = id
	model.mesh = ArrayMesh.new()
	for list: Array in [body_cells, fin_cells]:
		var vertices: PackedVector3Array = PackedVector3Array()
		var uv2: PackedVector2Array = PackedVector2Array()
		var indices: PackedInt32Array = PackedInt32Array()
		for t: int in list.size():
			var corners: Array = list[t]
			for k: int in 3:
				vertices.append(Vector3(t, k, 0.0))
				uv2.append(corners[k])
				indices.append(3 * t + k)
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_INDEX] = indices
		model.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	model.body = 0
	model.fin = 1
	return model


func _triangle_at(centre: Vector2) -> Array:
	return [centre, centre, centre]


func test_ac09_edge_the_atlas_cell_rule_follows_the_rule_13_layout() -> void:
	var guppy_back: Vector2 = Table.uv2_of(Table.cell_rect(3, 0))
	var guppy_flank: Vector2 = Table.uv2_of(Table.cell_rect(3, 1))
	var guppy_fin: Vector2 = Table.uv2_of(Table.cell_rect(3, 3))
	var eye: Vector2 = Table.uv2_of(Table.eye_rect())
	var good: Checks.FishModel = _synthetic_model(
		Api.GUPPY,
		[_triangle_at(guppy_back), _triangle_at(guppy_flank), _triangle_at(eye)],
		[_triangle_at(guppy_fin)]
	)
	assert_str("; ".join(Checks.atlas_cell_failures(good))).is_empty()
	# A triangle whose corners sit in two cells straddles them.
	var straddle: Checks.FishModel = _synthetic_model(
		Api.GUPPY,
		[[guppy_back, guppy_flank, guppy_back], _triangle_at(guppy_flank)],
		[_triangle_at(guppy_fin)]
	)
	assert_str("; ".join(Checks.atlas_cell_failures(straddle))).contains("corners differ")
	# A cell of another species (the betta, atlas row 4) is foreign to the guppy.
	var betta_fin: Vector2 = Table.uv2_of(Table.cell_rect(4, 3))
	var foreign: Checks.FishModel = _synthetic_model(
		Api.GUPPY, [_triangle_at(guppy_back)], [_triangle_at(betta_fin)]
	)
	assert_str("; ".join(Checks.atlas_cell_failures(foreign))).contains("outside the cells")
	# The corner of a sub-cell is not a cell centre.
	var corner: Vector2 = Vector2(Table.cell_rect(3, 0).position) / float(Table.ATLAS_SIZE)
	var off_centre: Checks.FishModel = _synthetic_model(
		Api.GUPPY, [_triangle_at(corner)], [_triangle_at(guppy_fin)]
	)
	assert_str("; ".join(Checks.atlas_cell_failures(off_centre))).contains("outside the cells")
	# Body and fin must not share a cell.
	var shared: Checks.FishModel = _synthetic_model(
		Api.GUPPY, [_triangle_at(guppy_back), _triangle_at(guppy_fin)], [_triangle_at(guppy_fin)]
	)
	assert_str("; ".join(Checks.atlas_cell_failures(shared))).contains("share cell")


func test_ac09_the_rule_13_layout_puts_the_four_new_species_where_the_plan_table_says() -> void:
	var expected: Dictionary[StringName, Vector2i] = {
		Api.GUPPY: Vector2i(16, 48),
		Api.BETTA: Vector2i(24, 48),
		Api.DISCUS: Vector2i(16, 50),
		Api.KUHLI: Vector2i(24, 50),
	}
	for id: StringName in expected:
		for column: int in 4:
			var rect: Rect2i = Table.cell_rect(Table.atlas_row(id), column)
			var wanted: Vector2i = expected[id] + Vector2i(2 * column, 0)
			assert_vector(Vector2(rect.position)).is_equal(Vector2(wanted))
			assert_vector(Vector2(rect.size)).is_equal(Vector2(2, 2))
