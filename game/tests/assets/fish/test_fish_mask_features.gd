# gdlint: disable=max-public-methods
extends GdUnitTestSuite
## #181 AC 10 and AC 12 (owner: technical-artist): the mask checks of the platy (the dark caudal
## spot: platy.mask_r_spot_coverage 2 to 8 percent of the body texels and mask_r_spot_centroid 0.90
## to 0.98) and the otocinclus (the one lateral stripe: otocinclus.mask_r_stripe_runs exactly 1 run
## on the PNG row 174, columns 0 to 127, and mask_r_stripe_span at least 0.80), measured with the
## formulas of the plan (fish_feature_checks.gd). The honey gourami and the goldfish paint neither
## R nor G (their pattern is the tint); the platy spot and the otocinclus stripe stay out of the
## tint. The edge cases are synthetic masks fed to the same measures.
## #180 AC 10 and AC 12 (owner: technical-artist): the 8 mask checks of the four new species, with
## the measures R7 to R11 of the plan (fish_feature_checks.gd): zebra_danio.mask_r_stripes (4 to 6)
## and mask_r_coverage (20 to 45 percent of the body texels), harlequin_rasbora.mask_r_coverage (8
## to 20 percent) and mask_r_centroid (0.55 to 0.75), rummy_nose_tetra.mask_g_nose (3 to 12 percent
## of the body texels, every G texel in the PNG rows 95 to 142) and mask_r_coverage (at least 2
## percent of the whole mask), cherry_barb.mask_r_stripes (exactly 1) and mask_r_length (at least
## 0.70). The stripes, the triangle and the red head stay out of the variant tint.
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
	assert_int(seen).override_failure_message("the table lists 15 mask checks").is_equal(15)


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


func test_180_ac10_every_mask_failure_of_the_table_is_empty_on_the_committed_masks() -> void:
	for id: StringName in Table.BATCH2:
		var mask: Image = Checks.load_mask(id)
		assert_object(mask).override_failure_message("%s: mask is missing" % id).is_not_null()
		if mask == null:
			continue
		var failures: PackedStringArray = Feat.species_failures(id, null, mask, Table.MASK)
		assert_str("\n".join(failures)).override_failure_message("\n".join(failures)).is_empty()


func test_180_ac10_the_stripes_the_triangle_and_the_red_head_stay_out_of_the_body_tint() -> void:
	for id: StringName in Table.BATCH2:
		var mask: Image = Checks.load_mask(id)
		if mask == null:
			assert_bool(false).override_failure_message("%s: mask is missing" % id).is_true()
			continue
		var tinted_r: int = 0
		var tinted_g: int = 0
		for y: int in mask.get_height():
			for x: int in mask.get_width():
				var texel: Color = mask.get_pixel(x, y)
				if texel.a8 <= Checks.BAND_TOLERANCE:
					continue
				if texel.r8 > Feat.MASK_THRESHOLD:
					tinted_r += 1
				if texel.g8 > Feat.MASK_THRESHOLD:
					tinted_g += 1
		(
			assert_int(tinted_r)
			. override_failure_message("%s: %d R texels are in the tinted region" % [id, tinted_r])
			. is_equal(0)
		)
		(
			assert_int(tinted_g)
			. override_failure_message(
				(
					"%s: %d G texels are in the tinted region (D3: A = 0 where G is set)"
					% [id, tinted_g]
				)
			)
			. is_equal(0)
		)


func test_180_ac10_only_the_rummy_nose_tetra_has_a_red_head() -> void:
	for id: StringName in [Api.ZEBRA, Api.RASBORA, Api.CHERRY]:
		var mask: Image = Checks.load_mask(id)
		if mask == null:
			assert_bool(false).override_failure_message("%s: mask is missing" % id).is_true()
			continue
		(
			assert_float(Feat.body_coverage(mask, Feat.CHANNEL_G))
			. override_failure_message("%s: G coverage must stay under 0.5 percent" % id)
			. is_less(0.005)
		)
	var rummy: Image = Checks.load_mask(Api.RUMMY)
	if rummy != null:
		assert_float(Feat.body_coverage(rummy, Feat.CHANNEL_G)).is_greater_equal(0.03)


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


# --- #180 synthetic edges (R7 to R11) ---


## A blank mask with `count` runs of `width` set R texels, `gap` apart, on row 174 from `first`.
func _stripes(count: int, width: int, gap: int, first: int = 0, row: int = 174) -> Image:
	var image: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color8(0, 0, 0, 0))
	var column: int = first
	for _stripe: int in count:
		for _step: int in width:
			if column < SIZE:
				image.set_pixel(column, row, Color8(255, 0, 0, 0))
			column += 1
		column += gap
	return image


func _blank() -> Image:
	var image: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color8(0, 0, 0, 0))
	return image


func _failure_of(id: StringName, image: Image, suffix: String) -> String:
	for entry: Dictionary in Table.checks(id, Table.MASK):
		var name_of: String = str(entry["name"])
		if name_of.ends_with(suffix):
			return Feat.failure(
				name_of, Feat.values(null, image, name_of), entry["lo"], entry["hi"]
			)
	return "no check %s" % suffix


func test_180_ac12_edge_the_count_line_is_row_174_and_the_danio_needs_4_to_6_stripes() -> void:
	assert_int(Feat.STRIPE_ROW).is_equal(174)
	for count: int in [4, 5, 6]:
		assert_int(Feat.row_run_count(_stripes(count, 6, 4))).is_equal(count)
		assert_str(_failure_of(Api.ZEBRA, _stripes(count, 6, 4), "mask_r_stripes")).is_empty()
	for count: int in [3, 7]:
		var message: String = _failure_of(Api.ZEBRA, _stripes(count, 6, 4), "mask_r_stripes")
		assert_str(message).contains("zebra_danio.mask_r_stripes").contains("measured")
	# Another row does not count.
	assert_int(Feat.row_run_count(_stripes(5, 6, 4, 0, 173))).is_equal(0)


func test_180_ac12_edge_the_cherry_barb_needs_exactly_one_stripe() -> void:
	assert_str(_failure_of(Api.CHERRY, _stripes(1, 20, 0), "mask_r_stripes")).is_empty()
	var two: String = _failure_of(Api.CHERRY, _stripes(2, 10, 10), "mask_r_stripes")
	assert_str(two).contains("cherry_barb.mask_r_stripes")
	var none: String = _failure_of(Api.CHERRY, _blank(), "mask_r_stripes")
	assert_str(none).contains("cherry_barb.mask_r_stripes")


func test_180_ac10_edge_a_stripe_run_of_one_texel_does_not_count_and_touching_runs_are_one(
) -> void:
	assert_int(Feat.row_run_count(_stripes(5, 1, 3))).is_equal(0)
	assert_int(Feat.row_run_count(_stripes(5, 2, 3))).is_equal(5)
	assert_int(Feat.row_run_count(_stripes(2, 3, 0))).is_equal(1)
	assert_int(Feat.row_run_count(_stripes(2, 3, 1))).is_equal(2)


func test_180_ac10_edge_the_column_limit_is_0_to_127() -> void:
	# A run that lies wholly in the columns 128 and up (the -X flank) is not counted.
	assert_int(Feat.row_run_count(_stripes(1, 10, 0, 128))).is_equal(0)
	assert_int(Feat.row_run_count(_stripes(3, 4, 4, 128))).is_equal(0)
	# A run that crosses the limit counts once, for its texels at 126 and 127.
	assert_int(Feat.row_run_count(_stripes(1, 6, 0, 124))).is_equal(1)
	# A single texel at 127 followed by one at 128 is a run of one inside the limit: not a stripe.
	assert_int(Feat.row_run_count(_stripes(1, 2, 0, 127))).is_equal(0)
	assert_int(Feat.row_run_count(_stripes(1, 2, 0, 126))).is_equal(1)
	assert_int(Feat.STRIPE_COLUMN_LAST).is_equal(127)


func test_180_ac10_edge_r_must_be_above_128_on_the_count_line() -> void:
	var image: Image = _blank()
	for x: int in range(10, 20):
		image.set_pixel(x, 174, Color8(128, 0, 0, 0))
	assert_int(Feat.row_run_count(image)).is_equal(0)
	for x: int in range(10, 20):
		image.set_pixel(x, 174, Color8(129, 0, 0, 0))
	assert_int(Feat.row_run_count(image)).is_equal(1)


func test_180_ac10_edge_a_g_texel_at_row_143_fails_and_rows_95_to_142_pass() -> void:
	var image: Image = _blank()
	for y: int in range(95, 143):
		for x: int in range(0, 256):
			if (x + y) % 4 == 0:
				image.set_pixel(x, y, Color8(0, 200, 0, 0))
	assert_int(Feat.g_texels_outside_nose_rows(image)).is_equal(0)
	assert_str(Feat.g_row_failure("rummy_nose_tetra.mask_g_nose", image)).is_empty()
	var row_96: Image = image.duplicate()
	row_96.set_pixel(3, 96, Color8(0, 200, 0, 0))
	assert_int(Feat.g_texels_outside_nose_rows(row_96)).is_equal(0)
	image.set_pixel(5, 143, Color8(0, 200, 0, 0))
	assert_int(Feat.g_texels_outside_nose_rows(image)).is_equal(1)
	var message: String = Feat.g_row_failure("rummy_nose_tetra.mask_g_nose", image)
	assert_str(message).contains("rummy_nose_tetra.mask_g_nose").contains("143").contains("142")
	var above: Image = _blank()
	above.set_pixel(5, 94, Color8(0, 200, 0, 0))
	assert_int(Feat.g_texels_outside_nose_rows(above)).is_equal(1)
	var failures: PackedStringArray = Feat.species_failures(Api.RUMMY, null, image, Table.MASK)
	assert_str("\n".join(failures)).contains("outside the rows")


func test_180_ac10_edge_the_g_nose_coverage_is_over_the_body_rows_with_the_bounds_3_to_12_percent(
) -> void:
	# 3 percent of 39,424 body texels is 1182.72: 1182 texels fail, 1183 pass.
	var image: Image = _blank()
	for index: int in 1182:
		image.set_pixel(index % SIZE, 97 + (index >> 8), Color8(0, 200, 0, 0))
	assert_str(_failure_of(Api.RUMMY, image, "mask_g_nose")).contains(
		"rummy_nose_tetra.mask_g_nose"
	)
	image.set_pixel(1182 % SIZE, 97 + (1182 >> 8), Color8(0, 200, 0, 0))
	assert_str(_failure_of(Api.RUMMY, image, "mask_g_nose")).is_empty()
	# Texels outside the body rows 97 to 250 are not body texels.
	var outside: Image = _blank()
	for index: int in 2000:
		outside.set_pixel(index % SIZE, 95 + (index >> 8) % 2, Color8(0, 200, 0, 0))
	assert_float(Feat.body_coverage(outside, Feat.CHANNEL_G)).is_equal(0.0)
	assert_int(Feat.BODY_TEXELS).is_equal(39424)


func test_180_ac10_edge_the_rummy_nose_tail_bars_are_counted_over_the_whole_mask() -> void:
	var image: Image = _blank()
	# 2 percent of 65,536 is 1310.72: 1310 texels fail, 1311 pass; the rows do not matter.
	for index: int in 1310:
		image.set_pixel(index % SIZE, 10 + (index >> 8), Color8(200, 0, 0, 0))
	assert_str(_failure_of(Api.RUMMY, image, "mask_r_coverage")).contains(
		"rummy_nose_tetra.mask_r_coverage"
	)
	image.set_pixel(1310 % SIZE, 10 + (1310 >> 8), Color8(200, 0, 0, 0))
	assert_str(_failure_of(Api.RUMMY, image, "mask_r_coverage")).is_empty()


func test_180_ac10_edge_the_danio_and_rasbora_coverage_is_over_the_body_texels() -> void:
	# The same 1311 texels in the body rows are 3.3 percent: below the danio 20 percent.
	var image: Image = _blank()
	for index: int in 1311:
		image.set_pixel(index % SIZE, 97 + (index >> 8), Color8(200, 0, 0, 0))
	assert_float(Feat.body_coverage(image, Feat.CHANNEL_R)).is_equal_approx(1311.0 / 39424.0, 1e-9)
	assert_str(_failure_of(Api.ZEBRA, image, "mask_r_coverage")).contains(
		"zebra_danio.mask_r_coverage"
	)
	assert_str(_failure_of(Api.RASBORA, image, "mask_r_coverage")).contains(
		"harlequin_rasbora.mask_r_coverage"
	)
	# 8 percent of 39,424 is 3153.92: 3154 texels pass the rasbora bound, 3153 do not.
	var rasbora: Image = _blank()
	for index: int in 3153:
		rasbora.set_pixel(index % SIZE, 97 + (index >> 8), Color8(200, 0, 0, 0))
	assert_str(_failure_of(Api.RASBORA, rasbora, "mask_r_coverage")).is_not_empty()
	rasbora.set_pixel(3153 % SIZE, 97 + (3153 >> 8), Color8(200, 0, 0, 0))
	assert_str(_failure_of(Api.RASBORA, rasbora, "mask_r_coverage")).is_empty()


func test_180_ac10_edge_the_centroid_is_the_mean_body_fraction_of_the_set_texels() -> void:
	assert_float(Feat.body_fraction(97)).is_equal_approx(((97.5 / 256.0) - 0.38) / 0.6, 1e-9)
	assert_float(Feat.body_fraction(174)).is_equal_approx(0.503, 0.001)
	assert_float(Feat.body_fraction(142)).is_equal_approx(0.294, 0.001)
	assert_float(Feat.body_fraction(143)).is_equal_approx(0.301, 0.001)
	var image: Image = _blank()
	for x: int in 20:
		image.set_pixel(x, 200, Color8(200, 0, 0, 0))
	assert_float(Feat.centroid(image, Feat.CHANNEL_R)).is_equal_approx(
		Feat.body_fraction(200), 1e-9
	)
	assert_float(Feat.centroid(_blank(), Feat.CHANNEL_R)).is_equal(-1.0)
	# The rasbora triangle on the front half (0.55 bound): rows 100 to 120 are about 0.0 to 0.1.
	var front: Image = _blank()
	for y: int in range(100, 120):
		front.set_pixel(10, y, Color8(200, 0, 0, 0))
	assert_str(_failure_of(Api.RASBORA, front, "mask_r_centroid")).contains(
		"harlequin_rasbora.mask_r_centroid"
	)
	# Rows 200 to 220 sit at about 0.66 to 0.74: inside 0.55 to 0.75 only at the rear half.
	var rear: Image = _blank()
	for y: int in range(190, 215):
		rear.set_pixel(10, y, Color8(200, 0, 0, 0))
	assert_str(_failure_of(Api.RASBORA, rear, "mask_r_centroid")).is_empty()
	# A centroid beyond 0.75 (the tail base) fails as well.
	var tail: Image = _blank()
	for y: int in range(240, 251):
		tail.set_pixel(10, y, Color8(200, 0, 0, 0))
	assert_str(_failure_of(Api.RASBORA, tail, "mask_r_centroid")).is_not_empty()


func test_180_ac10_edge_the_cherry_barb_stripe_must_span_70_percent_of_the_body_length() -> void:
	var long_stripe: Image = _blank()
	for y: int in range(100, 245):
		long_stripe.set_pixel(60, y, Color8(200, 0, 0, 0))
	assert_float(Feat.span_of(long_stripe, Feat.CHANNEL_R)).is_greater_equal(0.70)
	assert_str(_failure_of(Api.CHERRY, long_stripe, "mask_r_length")).is_empty()
	var short_stripe: Image = _blank()
	for y: int in range(130, 200):
		short_stripe.set_pixel(60, y, Color8(200, 0, 0, 0))
	assert_str(_failure_of(Api.CHERRY, short_stripe, "mask_r_length")).contains(
		"cherry_barb.mask_r_length"
	)
	assert_float(Feat.span_of(_blank(), Feat.CHANNEL_R)).is_equal(0.0)


# --- #181: platy spot, otocinclus stripe, plain bodies ---


## Rows `first` to `last` of one column set to R 200.
func _column_run(first: int, last: int, column: int = 60) -> Image:
	var image: Image = _blank()
	for y: int in range(first, last + 1):
		image.set_pixel(column, y, Color8(200, 0, 0, 0))
	return image


func test_181_ac10_every_mask_failure_of_the_batch_3_table_is_empty_on_the_committed_masks(
) -> void:
	for id: StringName in [Api.PLATY, Api.OTO]:
		var mask: Image = Checks.load_mask(id)
		assert_object(mask).override_failure_message("%s: mask is missing" % id).is_not_null()
		if mask == null:
			continue
		var failures: PackedStringArray = Feat.species_failures(id, null, mask, Table.MASK)
		assert_str("\n".join(failures)).override_failure_message("\n".join(failures)).is_empty()
		assert_int(Table.checks(id, Table.MASK).size()).is_equal(2)


func test_181_ac10_the_platy_spot_and_the_otocinclus_stripe_stay_out_of_the_body_tint() -> void:
	for id: StringName in [Api.PLATY, Api.OTO]:
		var mask: Image = Checks.load_mask(id)
		if mask == null:
			assert_bool(false).override_failure_message("%s: mask is missing" % id).is_true()
			continue
		var tinted_r: int = 0
		for y: int in mask.get_height():
			for x: int in mask.get_width():
				var texel: Color = mask.get_pixel(x, y)
				if texel.r8 > Feat.MASK_THRESHOLD and texel.a8 > Checks.BAND_TOLERANCE:
					tinted_r += 1
		(
			assert_int(tinted_r)
			. override_failure_message("%s: %d R texels are in the tinted region" % [id, tinted_r])
			. is_equal(0)
		)


func test_181_ac10_the_gourami_and_the_goldfish_paint_neither_r_nor_g_but_have_an_eye_band(
) -> void:
	for id: StringName in [Api.GOURAMI, Api.GOLDFISH]:
		assert_int(Table.checks(id, Table.MASK).size()).is_equal(0)
		var mask: Image = Checks.load_mask(id)
		if mask == null:
			assert_bool(false).override_failure_message("%s: mask is missing" % id).is_true()
			continue
		(
			assert_float(Feat.body_coverage(mask, Feat.CHANNEL_R))
			. override_failure_message("%s: R must be empty (the pattern is the tint)" % id)
			. is_equal(0.0)
		)
		(
			assert_float(Feat.body_coverage(mask, Feat.CHANNEL_G))
			. override_failure_message("%s: G must be empty" % id)
			. is_equal(0.0)
		)


func test_181_ac10_the_otocinclus_has_no_g_region_so_it_differs_from_the_neon_tetra() -> void:
	var mask: Image = Checks.load_mask(Api.OTO)
	if mask == null:
		assert_bool(false).override_failure_message("otocinclus: mask is missing").is_true()
		return
	assert_float(Feat.body_coverage(mask, Feat.CHANNEL_G)).is_less(0.005)


func test_181_ac12_the_spot_position_is_row_minus_97_plus_half_over_154() -> void:
	assert_float(Feat.spot_fraction(97)).is_equal_approx(0.5 / 154.0, 1e-9)
	assert_float(Feat.spot_fraction(250)).is_equal_approx(153.5 / 154.0, 1e-9)
	assert_float(Feat.spot_centroid(_blank())).is_equal(-1.0)
	assert_float(Feat.spot_centroid(_column_run(240, 240))).is_equal_approx(
		Feat.spot_fraction(240), 1e-9
	)


func test_181_ac12_edge_the_platy_centroid_is_0_90_to_0_98_inclusive() -> void:
	# Row 248 is 0.9838, rows 249 and 250 are 0.9903 and 0.9968 (the old bound 1.00 is gone).
	assert_str(_failure_of(Api.PLATY, _column_run(248, 250), "mask_r_spot_centroid")).contains(
		"platy.mask_r_spot_centroid"
	)
	assert_str(_failure_of(Api.PLATY, _column_run(248, 248), "mask_r_spot_centroid")).contains(
		"measured"
	)
	# Rows 236 (0.906) to 245 (0.964) are inside; rows 230 to 234 (0.867 to 0.893) are not.
	assert_str(_failure_of(Api.PLATY, _column_run(236, 245), "mask_r_spot_centroid")).is_empty()
	assert_str(_failure_of(Api.PLATY, _column_run(230, 234), "mask_r_spot_centroid")).contains(
		"platy.mask_r_spot_centroid"
	)
	# No R at all fails as well (centroid -1).
	assert_str(_failure_of(Api.PLATY, _blank(), "mask_r_spot_centroid")).is_not_empty()


func test_181_ac12_edge_the_platy_spot_covers_2_to_8_percent_of_the_body_texels() -> void:
	# 2 percent of 39,424 body texels is 788.48: 788 texels are below it, 789 reach it.
	assert_str(_spot_of(788)).contains("platy.mask_r_spot_coverage")
	assert_str(_spot_of(789)).is_empty()
	# 8 percent is 3,153.92: 3,153 texels are inside, 3,154 are above it.
	assert_str(_spot_of(3153)).is_empty()
	assert_str(_spot_of(3155)).contains("platy.mask_r_spot_coverage")


## The coverage failure of a platy mask with `count` R texels in the body rows (rows 200 and up).
func _spot_of(count: int) -> String:
	var image: Image = _blank()
	for index: int in count:
		image.set_pixel(index % 200, 200 + floori(index / 200.0), Color8(200, 0, 0, 0))
	return _failure_of(Api.PLATY, image, "mask_r_spot_coverage")


func test_181_ac12_edge_the_otocinclus_needs_exactly_one_run_on_row_174() -> void:
	assert_str(_failure_of(Api.OTO, _stripes(1, 100, 0, 10), "mask_r_stripe_runs")).is_empty()
	var two: String = _failure_of(Api.OTO, _stripes(2, 40, 10, 10), "mask_r_stripe_runs")
	assert_str(two).contains("otocinclus.mask_r_stripe_runs").contains("measured 2.0000")
	var none: String = _failure_of(Api.OTO, _blank(), "mask_r_stripe_runs")
	assert_str(none).contains("otocinclus.mask_r_stripe_runs")
	# A stripe on another row is not counted: no run on row 174.
	var other_row: String = _failure_of(Api.OTO, _stripes(1, 100, 0, 10, 173), "mask_r_stripe_runs")
	assert_str(other_row).contains("otocinclus.mask_r_stripe_runs")


func test_181_ac10_edge_a_one_texel_run_does_not_count_and_touching_runs_are_one() -> void:
	# A run of 1 texel is not a stripe: the count is 0 and the check fails.
	assert_str(_failure_of(Api.OTO, _stripes(1, 1, 0, 10), "mask_r_stripe_runs")).contains(
		"otocinclus.mask_r_stripe_runs"
	)
	# Two runs that touch are one run: exactly one, so the check passes.
	assert_str(_failure_of(Api.OTO, _stripes(2, 30, 0, 10), "mask_r_stripe_runs")).is_empty()
	# A one-texel run next to a real stripe does not make two.
	var image: Image = _stripes(1, 60, 0, 10)
	image.set_pixel(100, 174, Color8(255, 0, 0, 0))
	assert_str(_failure_of(Api.OTO, image, "mask_r_stripe_runs")).is_empty()


func test_181_ac10_edge_the_otocinclus_count_line_is_limited_to_the_columns_0_to_127() -> void:
	# The mirrored stripe in the columns 128 and up is not counted again.
	var image: Image = _stripes(1, 60, 0, 10)
	for column: int in range(150, 210):
		image.set_pixel(column, 174, Color8(255, 0, 0, 0))
	assert_str(_failure_of(Api.OTO, image, "mask_r_stripe_runs")).is_empty()
	# A stripe wholly in the columns 128 and up is no stripe at all.
	assert_str(_failure_of(Api.OTO, _stripes(1, 60, 0, 150), "mask_r_stripe_runs")).is_not_empty()


func test_181_ac12_edge_the_otocinclus_stripe_span_is_at_least_0_80_inclusive() -> void:
	# 0.80 of 154 rows is 123.2: 123 rows (0.7987) fail, 124 rows (0.8052) pass; 122 rows give 0.792.
	assert_float(Feat.stripe_span(_column_run(100, 221))).is_equal_approx(122.0 / 154.0, 1e-9)
	assert_str(_failure_of(Api.OTO, _column_run(100, 221), "mask_r_stripe_span")).contains(
		"otocinclus.mask_r_stripe_span"
	)
	assert_str(_failure_of(Api.OTO, _column_run(100, 222), "mask_r_stripe_span")).contains(
		"otocinclus.mask_r_stripe_span"
	)
	assert_str(_failure_of(Api.OTO, _column_run(100, 223), "mask_r_stripe_span")).is_empty()
	# The span is the highest row minus the lowest row plus 1 over 154, not the texel count.
	var broken: Image = _column_run(100, 120)
	for y: int in range(200, 224):
		broken.set_pixel(60, y, Color8(200, 0, 0, 0))
	assert_float(Feat.stripe_span(broken)).is_equal_approx(124.0 / 154.0, 1e-9)
	assert_float(Feat.stripe_span(_blank())).is_equal(0.0)


func test_181_ac12_edge_the_span_counts_only_the_columns_0_to_127_and_the_body_rows() -> void:
	assert_float(Feat.stripe_span(_column_run(100, 240, 150))).is_equal(0.0)
	assert_float(Feat.stripe_span(_column_run(10, 90))).is_equal(0.0)
