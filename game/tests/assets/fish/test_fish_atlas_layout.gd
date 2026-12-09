extends GdUnitTestSuite
## #179 AC 23 (owner: technical-artist; replaces the 4 x 4 flat cell test of #34 AC 35): the shared
## game/assets/fish/fish_palette_atlas.png keeps the layout of ADR 0013 rule 13. It is 64 x 64 px;
## every pixel of the #34 grid of 4 x 4 cells of 16 px is as on develop (branch A), except inside
## cell (1, 3), which is a sub-grid of 8 x 8 flat cells of 2 x 2 px holding 16 species slots (back,
## flank, belly, fin per slot). Slots 0 to 3 are the guppy, betta, discus and kuhli loach (their
## base colour matches colour variant 0), slots 4 to 7 are the zebra danio, harlequin rasbora,
## rummy-nose tetra and cherry barb of #180 (same rule), slots 8 to 11 are the placeholder #808080
## of the 4 later species (BA decision Q5), slots 12 to 15 keep the old colour #3A3F47 of cell
## (1, 3). #180 AC 25: slots 0 to 3 and every other pixel of the atlas are as on develop 67c1115.
## Test decisions: "matched to variant 0" means that the body cell (back, flank or belly) nearest
## to the variant 0 colour is within 15 of 255 per channel of it; the pixel colours of the earlier
## cells are the develop palette of fish_species.py (FISH_ATLAS_PALETTE) as written out below.

const Api := preload("res://tests/helpers/fish_api.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")

const ATLAS := "res://assets/fish/fish_palette_atlas.png"
const MATCH_TOLERANCE := 15.0 / 255.0
## The #34 cells on develop (sRGB), row by row, column by column; (1, 3) is the sub-grid now.
const DEVELOP_CELLS: Array[Array] = [
	["#4E5A48", "#B4C2C4", "#ECEFEC", "#DCE3E4"],
	["#BDC1B8", "#D0D6D4", "#EDEEE8", "#C8CFCF"],
	["#5C5233", "#9A7A4B", "#E4C8B2", "#D2C3A3"],
	["#14161A", "", "#8A929C", "#F4F1EA"],
]

## #180 AC 25: the sub-cells of slots 0 to 3 (the B29a species) are as on develop 67c1115.
const DEVELOP_SLOTS: Array[Array] = [
	["#8F978B", "#B5BCB0", "#DDE1D8", "#C3CBC6"],
	["#8A1A22", "#B3262E", "#C4444A", "#A8222C"],
	["#895F36", "#B07A45", "#C8A27D", "#A2703F"],
	["#A97157", "#D9916F", "#E8BDA9", "#E1A78C"],
]
## SHA-256 of the RGBA8 data of the develop atlas with the 16 sub-cells of slots 4 to 7 cleared to
## transparent black: every other pixel of the atlas (the #34 cells, slots 0 to 3, slots 8 to 15).
const DEVELOP_REST_HASH := "0fc6ab2ce3ab2b4818b90f27fe906cc63996ac791ed38b1ddf217d97adc6dfad"


func _atlas() -> Image:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(ATLAS)
	assert_int(bytes.size()).override_failure_message("%s is missing" % ATLAS).is_greater(0)
	var image: Image = Image.new()
	if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK:
		return null
	image.convert(Image.FORMAT_RGBA8)
	return image


func _flat(image: Image, rect: Rect2i) -> bool:
	var corner: Color = image.get_pixelv(rect.position)
	for y: int in rect.size.y:
		for x: int in rect.size.x:
			if image.get_pixel(rect.position.x + x, rect.position.y + y) != corner:
				return false
	return true


func _colour(image: Image, rect: Rect2i) -> Color:
	return image.get_pixelv(rect.position)


func _hex(colour: Color) -> String:
	return "#" + colour.to_html(false).to_upper()


func test_ac23_the_atlas_is_64_by_64() -> void:
	var image: Image = _atlas()
	if image == null:
		return
	assert_int(image.get_width()).is_equal(64)
	assert_int(image.get_height()).is_equal(64)


func test_ac23_every_earlier_cell_is_flat_and_keeps_its_develop_colour() -> void:
	var image: Image = _atlas()
	if image == null:
		return
	for row: int in 4:
		for column: int in 4:
			if row == 3 and column == 1:
				continue
			var rect: Rect2i = Rect2i(column * 16, row * 16, 16, 16)
			var label: String = "cell (%d, %d)" % [column, row]
			(
				assert_bool(_flat(image, rect))
				. override_failure_message(label + " is not flat")
				. is_true()
			)
			(
				assert_str(_hex(_colour(image, rect)))
				. override_failure_message(
					label + " changed its colour (it is the cell of an earlier species)"
				)
				. is_equal(DEVELOP_CELLS[row][column])
			)


func test_ac23_cell_1_3_is_a_sub_grid_of_flat_2_by_2_cells() -> void:
	var image: Image = _atlas()
	if image == null:
		return
	for sub_row: int in 8:
		for sub_column: int in 8:
			var rect: Rect2i = Rect2i(16 + 2 * sub_column, 48 + 2 * sub_row, 2, 2)
			(
				assert_bool(_flat(image, rect))
				. override_failure_message(
					"sub-cell %d, %d of cell (1, 3) is not flat" % [sub_column, sub_row]
				)
				. is_true()
			)


func test_ac23_the_later_slots_hold_the_placeholder_and_the_spare_slots_the_old_colour() -> void:
	var image: Image = _atlas()
	if image == null:
		return
	for slot: int in Table.SLOT_COUNT:
		if slot < 8:
			continue
		var wanted: String = Table.PLACEHOLDER if slot < 12 else Table.SPARE
		for column: int in Table.COLUMNS:
			var rect: Rect2i = Table.cell_rect(3 + slot, column)
			(
				assert_str(_hex(_colour(image, rect)))
				. override_failure_message("slot %d column %d is not %s" % [slot, column, wanted])
				. is_equal(wanted)
			)


func test_ac23_the_slots_of_the_eight_new_species_hold_their_own_colours() -> void:
	var image: Image = _atlas()
	if image == null:
		return
	var seen: Dictionary = {}
	for id: StringName in Table.NEW:
		var rects: Array[Rect2i] = []
		for column: int in Table.COLUMNS:
			rects.append(Table.cell_rect(Table.atlas_row(id), column))
		for rect: Rect2i in rects:
			var colour: String = _hex(_colour(image, rect))
			(
				assert_bool(colour != Table.PLACEHOLDER and colour != Table.SPARE)
				. override_failure_message("%s: a cell of the species is still %s" % [id, colour])
				. is_true()
			)
		seen[_hex(_colour(image, rects[1]))] = true
		var variant0: Color = Color.html(str(Table.row(id)["variant0"]))
		var best: float = INF
		for column: int in 3:
			var colour_c: Color = _colour(image, rects[column])
			var distance: float = maxf(
				absf(colour_c.r - variant0.r),
				maxf(absf(colour_c.g - variant0.g), absf(colour_c.b - variant0.b))
			)
			best = minf(best, distance)
		(
			assert_float(best)
			. override_failure_message(
				(
					"%s: no body cell is within 15/255 of variant 0 %s"
					% [id, Table.row(id)["variant0"]]
				)
			)
			. is_less_equal(MATCH_TOLERANCE)
		)
	assert_int(seen.size()).override_failure_message("the eight flank colours differ").is_equal(8)


func test_ac23_the_slot_to_pixel_mapping_of_rule_13() -> void:
	# Slot k, column c: x = 16 + 2 * (4 * (k % 2) + c), y = 48 + 2 * (k / 2); UV2 is the centre.
	for slot: int in Table.SLOT_COUNT:
		for column: int in Table.COLUMNS:
			var rect: Rect2i = Table.cell_rect(3 + slot, column)
			assert_int(rect.position.x).is_equal(16 + 2 * (4 * (slot % 2) + column))
			assert_int(rect.position.y).is_equal(48 + 2 * (slot >> 1))
			var uv2: Vector2 = Table.uv2_of(rect)
			assert_float(uv2.x * 64.0).is_equal(float(rect.position.x) + 1.0)
			assert_float(uv2.y * 64.0).is_equal(float(rect.position.y) + 1.0)
	var guppy_back: Vector2 = Table.uv2_of(Table.cell_rect(Table.atlas_row(Api.GUPPY), 0))
	assert_vector(guppy_back).is_equal(Vector2(17.0 / 64.0, 49.0 / 64.0))
	# The #34 cells keep their UV2: the centre of a 16 px cell.
	assert_vector(Table.uv2_of(Table.cell_rect(1, 2))).is_equal(Vector2(40.0 / 64.0, 24.0 / 64.0))
	assert_vector(Table.uv2_of(Table.eye_rect())).is_equal(Vector2(8.0 / 64.0, 56.0 / 64.0))


func test_ac23_edge_the_species_rows_are_unique_and_inside_the_15_rows() -> void:
	var seen: Dictionary = {}
	for id: StringName in Api.IDS:
		var row: int = Table.atlas_row(id)
		assert_int(row).is_between(0, 14)
		(
			assert_bool(seen.has(row))
			. override_failure_message("atlas_row %d is used twice" % row)
			. is_false()
		)
		seen[row] = true


func test_ac23_the_atlas_import_is_lossless_without_mipmaps() -> void:
	var config: ConfigFile = ConfigFile.new()
	var loaded: bool = config.load(ATLAS + ".import") == OK
	assert_bool(loaded).override_failure_message("missing: %s.import" % ATLAS).is_true()
	if not loaded:
		return
	assert_int(config.get_value("params", "compress/mode", -1)).is_equal(0)
	assert_bool(config.get_value("params", "mipmaps/generate", true)).is_false()
	assert_int(config.get_value("params", "detect_3d/compress_to", -1)).is_equal(0)
	assert_bool(config.get_value("params", "process/premult_alpha", true)).is_false()
	(
		assert_str(FileAccess.get_sha256(ATLAS + ".import"))
		. override_failure_message("the atlas .import file changed")
		. is_equal("dd8c81037637233a39a8ce3e2fb18de0775eba331c0b87ef12162ed094c54cd5")
	)


func test_180_ac25_slots_0_to_3_keep_their_develop_colours() -> void:
	var image: Image = _atlas()
	if image == null:
		return
	for slot: int in 4:
		for column: int in Table.COLUMNS:
			var rect: Rect2i = Table.cell_rect(3 + slot, column)
			(
				assert_str(_hex(_colour(image, rect)))
				. override_failure_message(
					"slot %d column %d (an earlier species) changed colour" % [slot, column]
				)
				. is_equal(DEVELOP_SLOTS[slot][column])
			)


func test_180_ac25_every_pixel_outside_slots_4_to_7_is_as_on_develop() -> void:
	var image: Image = _atlas()
	if image == null:
		return
	for slot: int in range(4, 8):
		for column: int in Table.COLUMNS:
			image.fill_rect(Table.cell_rect(3 + slot, column), Color8(0, 0, 0, 0))
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(image.get_data())
	(
		assert_str(context.finish().hex_encode())
		. override_failure_message(
			"an atlas pixel outside the slots 4 to 7 differs from develop 67c1115"
		)
		. is_equal(DEVELOP_REST_HASH)
	)


func test_180_ac25_the_batch_2_slots_are_the_slots_4_to_7_of_rule_13() -> void:
	var wanted: Dictionary[StringName, Vector2i] = {
		Api.ZEBRA: Vector2i(16, 52),
		Api.RASBORA: Vector2i(24, 52),
		Api.RUMMY: Vector2i(16, 54),
		Api.CHERRY: Vector2i(24, 54),
	}
	for id: StringName in wanted:
		(
			assert_vector(Table.cell_rect(Table.atlas_row(id), 0).position)
			. override_failure_message("%s: back cell is not at %s" % [id, wanted[id]])
			. is_equal(wanted[id])
		)
