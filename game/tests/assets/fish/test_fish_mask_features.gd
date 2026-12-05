extends GdUnitTestSuite
## #179 AC 10 (owner: technical-artist): the R region of the new masks carries the pattern that
## the recognisable features need, counted with the rule R5 of the plan (column x = 64, rows 97 to
## 250, R above 128, a run of at least 2 set texels is one bar or band, touching texels are one
## run, the guppy coverage is counted over the whole mask). The three mask checks come from the one
## species table: guppy.mask_r_coverage (at least 2 percent), discus.mask_r_bars (5 to 9) and
## kuhli_loach.mask_r_bands (10 to 15). The discus bars and the kuhli bands stay dark in every
## variant (tint_excludes_pattern_r): no body-alpha texel has R above 128. The edge cases are
## synthetic masks fed to the same counter.

const Api := preload("res://tests/helpers/fish_api.gd")
const Checks := preload("res://tests/helpers/fish_species_checks.gd")
const Feat := preload("res://tests/helpers/fish_feature_checks.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")

const SIZE := 256


## A blank mask with `count` runs of `width` set texels, `gap` unset texels apart, on the line.
func _bars(count: int, width: int, gap: int, first_row: int = 97) -> Image:
	var image: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color8(0, 0, 0, 0))
	var row: int = first_row
	for _bar: int in count:
		for _step: int in width:
			image.set_pixel(Feat.COUNT_COLUMN, row, Color8(255, 0, 0, 0))
			row += 1
		row += gap
	return image


func test_ac10_every_named_mask_check_of_the_table_passes_on_the_committed_masks() -> void:
	var seen: int = 0
	for id: StringName in Api.IDS:
		for entry: Dictionary in Table.checks(id, Table.MASK):
			seen += 1
			var mask: Image = Checks.load_mask(id)
			assert_object(mask).override_failure_message("%s: mask is missing" % id).is_not_null()
			if mask == null:
				continue
			var name_of: String = str(entry["name"])
			var message: String = Feat.failure(
				name_of, Feat.values(null, mask, name_of), entry["lo"], entry["hi"]
			)
			assert_str(message).is_empty()
	assert_int(seen).override_failure_message("the table lists 3 mask checks").is_equal(3)


func test_ac10_the_discus_bars_and_the_kuhli_bands_stay_out_of_the_body_tint() -> void:
	for id: StringName in [Api.DISCUS, Api.KUHLI]:
		var mask: Image = Checks.load_mask(id)
		assert_object(mask).override_failure_message("%s: mask is missing" % id).is_not_null()
		if mask == null:
			continue
		var tinted_pattern: int = 0
		for y: int in mask.get_height():
			for x: int in mask.get_width():
				var texel: Color = mask.get_pixel(x, y)
				if texel.r8 > Feat.MASK_THRESHOLD and texel.a8 > Checks.BAND_TOLERANCE:
					tinted_pattern += 1
		(
			assert_int(tinted_pattern)
			. override_failure_message(
				"%s: %d R texels are in the tinted body region" % [id, tinted_pattern]
			)
			. is_equal(0)
		)


func test_ac10_the_discus_and_kuhli_pattern_crosses_the_flank_line_of_the_count() -> void:
	# The count line is the +X flank side line (u = 0.25); a mask whose R region misses it would
	# count zero, which the named checks report as a missing feature.
	for id: StringName in [Api.DISCUS, Api.KUHLI]:
		var mask: Image = Checks.load_mask(id)
		if mask == null:
			assert_bool(false).override_failure_message("%s: mask is missing" % id).is_true()
			continue
		(
			assert_int(Feat.run_count(mask))
			. override_failure_message("%s: no run on x = 64" % id)
			. is_greater(0)
		)


func test_ac10_edge_a_synthetic_mask_with_12_bands_counts_12() -> void:
	assert_int(Feat.run_count(_bars(12, 3, 2))).is_equal(12)


func test_ac10_edge_touching_runs_count_as_one() -> void:
	var image: Image = _bars(1, 6, 0)
	assert_int(Feat.run_count(image)).is_equal(1)
	# Two runs that touch (no unset texel between them) are one.
	var touching: Image = _bars(2, 3, 0)
	assert_int(Feat.run_count(touching)).is_equal(1)


func test_ac10_edge_one_unset_texel_separates_two_runs() -> void:
	assert_int(Feat.run_count(_bars(2, 3, 1))).is_equal(2)


func test_ac10_edge_a_run_of_one_texel_is_not_a_band() -> void:
	assert_int(Feat.run_count(_bars(5, 1, 3))).is_equal(0)
	assert_int(Feat.run_count(_bars(5, 2, 3))).is_equal(5)


func test_ac10_edge_only_the_rows_97_to_250_of_column_64_count() -> void:
	var image: Image = _bars(3, 3, 3, 10)
	assert_int(Feat.run_count(image)).is_equal(0)
	var other: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	other.fill(Color8(0, 0, 0, 0))
	for y: int in range(100, 120):
		other.set_pixel(63, y, Color8(255, 0, 0, 0))
		other.set_pixel(65, y, Color8(255, 0, 0, 0))
	assert_int(Feat.run_count(other)).is_equal(0)


func test_ac10_edge_r_must_be_above_128_to_count() -> void:
	var image: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color8(0, 0, 0, 0))
	for y: int in range(100, 110):
		image.set_pixel(Feat.COUNT_COLUMN, y, Color8(128, 0, 0, 0))
	assert_int(Feat.run_count(image)).is_equal(0)
	for y: int in range(100, 110):
		image.set_pixel(Feat.COUNT_COLUMN, y, Color8(129, 0, 0, 0))
	assert_int(Feat.run_count(image)).is_equal(1)


func test_ac10_edge_the_counts_outside_the_bounds_fail_and_name_the_check() -> void:
	var bars: Array = Table.checks(Api.DISCUS, Table.MASK)
	var entry: Dictionary = bars[0]
	var name_of: String = str(entry["name"])
	for count: int in [4, 10]:
		var found: Array[float] = [float(Feat.run_count(_bars(count, 3, 2)))]
		var message: String = Feat.failure(name_of, found, entry["lo"], entry["hi"])
		assert_str(message).contains("discus.mask_r_bars").contains("measured").contains("bounds")
	for count: int in [5, 9]:
		var found: Array[float] = [float(Feat.run_count(_bars(count, 3, 2)))]
		assert_str(Feat.failure(name_of, found, entry["lo"], entry["hi"])).is_empty()
	var bands: Dictionary = Table.checks(Api.KUHLI, Table.MASK)[0]
	for count: int in [9, 16]:
		var found: Array[float] = [float(Feat.run_count(_bars(count, 3, 1)))]
		assert_str(Feat.failure(str(bands["name"]), found, bands["lo"], bands["hi"])).is_not_empty()
	for count: int in [10, 15]:
		var found: Array[float] = [float(Feat.run_count(_bars(count, 3, 1)))]
		assert_str(Feat.failure(str(bands["name"]), found, bands["lo"], bands["hi"])).is_empty()


func test_ac10_edge_the_guppy_coverage_is_counted_over_the_whole_mask_with_r_above_128() -> void:
	var entry: Dictionary = Table.checks(Api.GUPPY, Table.MASK)[0]
	var name_of: String = str(entry["name"])
	assert_str(name_of).is_equal("guppy.mask_r_coverage")
	var image: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color8(0, 0, 0, 0))
	# 2 percent of 65536 texels is 1310.72: 1310 texels are below it, 1311 reach it.
	for index: int in 1310:
		image.set_pixel(index % SIZE, index >> 8, Color8(200, 0, 0, 0))
	var low: Array[float] = [Feat.red_coverage(image)]
	assert_str(Feat.failure(name_of, low, entry["lo"], entry["hi"])).contains(
		"guppy.mask_r_coverage"
	)
	image.set_pixel(1310 % SIZE, 1310 >> 8, Color8(200, 0, 0, 0))
	var enough: Array[float] = [Feat.red_coverage(image)]
	assert_str(Feat.failure(name_of, enough, entry["lo"], entry["hi"])).is_empty()
	# A texel at exactly 128 does not count.
	var edge: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	edge.fill(Color8(128, 0, 0, 0))
	assert_float(Feat.red_coverage(edge)).is_equal(0.0)
