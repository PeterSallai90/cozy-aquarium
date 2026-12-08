extends RefCounted
## The one species table of #179 AC 24. The model, mask, size, feature, bend, atlas and scene tests
## take their species from here (through FishApi.IDS), so a later batch adds a row and removes
## nothing else, and removing a row removes its checks. The catalog tests keep their own value
## tables keyed by id and guard that their key set equals ids() (see guard_failures).
##
## Row fields: atlas_row (ADR 0013 rule 13: rows 0 to 2 are the #34 rows, row 3 + k is slot k of
## cell (1, 3)), adult_cm (catalog adult_length_cm, standard length), total_units (AC 11: total
## length in body units, barbels excluded, inclusive), latin (the catalog scientific_name), names
## of the two languages (new species only; the descriptions are in test_fish_strings), variant0
## (hex of colour variant 0, new species only: the atlas base colour is matched to it) and checks:
## the named checks of the
## domain BA flat list ("geometry" is AC 12, "mask" is AC 10), bounds inclusive, INF meaning "no
## upper bound".
## Test decision: the three earlier species carry no named check here (their silhouette rules of
## #34 AC 10 stay in fish_species_checks.gd); the 19 checks of #179 belong to the four species of
## B29a and the 12 checks of #180 to the four species of B29b (NEW holds all eight).

const NEON: StringName = &"neon_tetra"
const ANGEL: StringName = &"angelfish"
const CORY: StringName = &"bronze_corydoras"
const GUPPY: StringName = &"guppy"
const BETTA: StringName = &"betta"
const DISCUS: StringName = &"discus"
const KUHLI: StringName = &"kuhli_loach"
const ZEBRA: StringName = &"zebra_danio"
const RASBORA: StringName = &"harlequin_rasbora"
const RUMMY: StringName = &"rummy_nose_tetra"
const CHERRY: StringName = &"cherry_barb"

## The three #34 species.
const EARLIER: Array[StringName] = [NEON, ANGEL, CORY]
## The four species of B29a (#179): pinned byte for byte by #180 AC 25.
const BATCH1: Array[StringName] = [GUPPY, BETTA, DISCUS, KUHLI]
## The four species of B29b (#180).
const BATCH2: Array[StringName] = [ZEBRA, RASBORA, RUMMY, CHERRY]
## Every species that is not one of the #34 three (named checks, names, variant 0 and own atlas
## slot); a later batch appends its ids here.
const NEW: Array[StringName] = [GUPPY, BETTA, DISCUS, KUHLI, ZEBRA, RASBORA, RUMMY, CHERRY]
## The five shoalers of #180 AC 24.
const SHOALERS: Array[StringName] = [NEON, ZEBRA, RASBORA, RUMMY, CHERRY]
const IDS: Array[StringName] = [
	NEON, ANGEL, CORY, GUPPY, BETTA, DISCUS, KUHLI, ZEBRA, RASBORA, RUMMY, CHERRY
]

const GEOMETRY := "geometry"
const MASK := "mask"

const ROWS: Dictionary[StringName, Dictionary] = {
	&"neon_tetra":
	{
		"atlas_row": 0,
		"adult_cm": 3.0,
		"total_units": Vector2(1.15, 1.40),
		"latin": "Paracheirodon innesi",
		"checks": [],
	},
	&"angelfish":
	{
		"atlas_row": 1,
		"adult_cm": 12.0,
		"total_units": Vector2(1.25, 1.40),
		"latin": "Pterophyllum scalare",
		"checks": [],
	},
	&"bronze_corydoras":
	{
		"atlas_row": 2,
		"adult_cm": 5.5,
		"total_units": Vector2(1.20, 1.30),
		"latin": "Corydoras aeneus",
		"checks": [],
	},
	&"guppy":
	{
		"atlas_row": 3,
		"adult_cm": 3.5,
		"total_units": Vector2(5.25 / 3.5, 6.65 / 3.5),
		"latin": "Poecilia reticulata",
		"variant0": "#B5BCB0",
		"name_en": "Guppy",
		"name_hu": "Guppi",
		"checks":
		[
			{"name": "guppy.tail_length", "kind": GEOMETRY, "lo": 0.50, "hi": 0.90},
			{"name": "guppy.tail_span", "kind": GEOMETRY, "lo": 0.45, "hi": 0.80},
			{"name": "guppy.tail_span_vs_body", "kind": GEOMETRY, "lo": 1.8, "hi": INF},
			{"name": "guppy.body_depth", "kind": GEOMETRY, "lo": 0.20, "hi": 0.30},
			{"name": "guppy.mask_r_coverage", "kind": MASK, "lo": 0.02, "hi": INF},
		],
	},
	&"betta":
	{
		"atlas_row": 4,
		"adult_cm": 5.0,
		"total_units": Vector2(1.5, 2.0),
		"latin": "Betta splendens",
		"variant0": "#B3262E",
		"name_en": "Siamese fighting fish",
		"name_hu": "Sziámi harcoshal",
		"checks":
		[
			{"name": "betta.total_length", "kind": GEOMETRY, "lo": 1.5, "hi": 2.0},
			{"name": "betta.tail_length", "kind": GEOMETRY, "lo": 0.50, "hi": 1.00},
			{"name": "betta.tail_span", "kind": GEOMETRY, "lo": 0.60, "hi": INF},
			{"name": "betta.anal_fin_depth", "kind": GEOMETRY, "lo": 0.30, "hi": 0.55},
			{"name": "betta.body_depth", "kind": GEOMETRY, "lo": 0.22, "hi": 0.30},
			{"name": "betta.height_vs_body", "kind": GEOMETRY, "lo": 2.5, "hi": INF},
		],
	},
	&"discus":
	{
		"atlas_row": 5,
		"adult_cm": 14.0,
		"total_units": Vector2(15.0 / 14.0, 17.5 / 14.0),
		"latin": "Symphysodon aequifasciatus",
		"variant0": "#B07A45",
		"name_en": "Discus",
		"name_hu": "Diszkoszhal",
		"checks":
		[
			{"name": "discus.body_depth", "kind": GEOMETRY, "lo": 0.85, "hi": 1.05},
			{"name": "discus.body_width", "kind": GEOMETRY, "lo": 0.18, "hi": 0.30},
			{"name": "discus.tail_length", "kind": GEOMETRY, "lo": 0.0, "hi": 0.25},
			{"name": "discus.mask_r_bars", "kind": MASK, "lo": 5.0, "hi": 9.0},
			# The plan constraint (technical plan section 2.2): the smallest tank leaves a 19 cm
			# column, so the total height stays at most 1.35 SL.
			{"name": "discus.total_height_cap", "kind": GEOMETRY, "lo": 0.0, "hi": 1.35},
		],
	},
	&"kuhli_loach":
	{
		"atlas_row": 6,
		"adult_cm": 9.0,
		"total_units": Vector2(9.2 / 9.0, 10.0 / 9.0),
		"latin": "Pangio semicincta",
		"variant0": "#D9916F",
		"name_en": "Kuhli loach",
		"name_hu": "Párduccsík",
		"checks":
		[
			{"name": "kuhli_loach.body_depth", "kind": GEOMETRY, "lo": 0.07, "hi": 0.13},
			{"name": "kuhli_loach.mask_r_bands", "kind": MASK, "lo": 10.0, "hi": 15.0},
			{"name": "kuhli_loach.barbel_pairs", "kind": GEOMETRY, "lo": 2.0, "hi": 3.0},
			{"name": "kuhli_loach.barbel_length", "kind": GEOMETRY, "lo": 0.03, "hi": 0.08},
		],
	},
	&"zebra_danio":
	{
		"atlas_row": 7,
		"adult_cm": 4.0,
		"total_units": Vector2(1.15, 1.30),
		"latin": "Danio rerio",
		"variant0": "#D6C58A",
		"name_en": "Zebra danio",
		"name_hu": "Zebradánió",
		"checks":
		[
			{"name": "zebra_danio.body_depth", "kind": GEOMETRY, "lo": 0.20, "hi": 0.27},
			{"name": "zebra_danio.mask_r_stripes", "kind": MASK, "lo": 4.0, "hi": 6.0},
			{"name": "zebra_danio.mask_r_coverage", "kind": MASK, "lo": 0.20, "hi": 0.45},
		],
	},
	&"harlequin_rasbora":
	{
		"atlas_row": 8,
		"adult_cm": 4.5,
		"total_units": Vector2(1.15, 1.30),
		"latin": "Trigonostigma heteromorpha",
		"variant0": "#D4824A",
		"name_en": "Harlequin rasbora",
		"name_hu": "Ékfoltos razbóra",
		"checks":
		[
			{"name": "harlequin_rasbora.body_depth", "kind": GEOMETRY, "lo": 0.32, "hi": 0.40},
			{"name": "harlequin_rasbora.mask_r_coverage", "kind": MASK, "lo": 0.08, "hi": 0.20},
			{"name": "harlequin_rasbora.mask_r_centroid", "kind": MASK, "lo": 0.55, "hi": 0.75},
		],
	},
	&"rummy_nose_tetra":
	{
		"atlas_row": 9,
		"adult_cm": 4.2,
		"total_units": Vector2(1.15, 1.30),
		"latin": "Hemigrammus rhodostomus",
		"variant0": "#B9B98A",
		"name_en": "Rummy-nose tetra",
		"name_hu": "Vörösorrú pontylazac",
		"checks":
		[
			{"name": "rummy_nose_tetra.body_depth", "kind": GEOMETRY, "lo": 0.24, "hi": 0.30},
			{"name": "rummy_nose_tetra.mask_g_nose", "kind": MASK, "lo": 0.03, "hi": 0.12},
			{"name": "rummy_nose_tetra.mask_r_coverage", "kind": MASK, "lo": 0.02, "hi": INF},
		],
	},
	&"cherry_barb":
	{
		"atlas_row": 10,
		"adult_cm": 3.8,
		"total_units": Vector2(1.15, 1.30),
		"latin": "Puntius titteya",
		"variant0": "#D9444A",
		"name_en": "Cherry barb",
		"name_hu": "Karcsú díszmárna",
		"checks":
		[
			{"name": "cherry_barb.body_depth", "kind": GEOMETRY, "lo": 0.25, "hi": 0.32},
			{"name": "cherry_barb.mask_r_stripes", "kind": MASK, "lo": 1.0, "hi": 1.0},
			{"name": "cherry_barb.mask_r_length", "kind": MASK, "lo": 0.70, "hi": INF},
		],
	},
}

## The Hungarian and English name of the new species (AC 7) and the text of the key whose caption
## changed (AC 32).
const CARD_LENGTH_EN := "Adult standard length"
const CARD_LENGTH_HU := "Kifejlett standard hossz"

## ADR 0013 rule 13: the #34 cells are 16 px, the sub-cells of cell (1, 3) are 2 px.
const ATLAS_SIZE := 64
const CELL_PX := 16
const SUB_PX := 2
const SLOT_ORIGIN := Vector2i(16, 48)
const EYE_CELL := Vector2i(0, 3)
const SLOT_COUNT := 16
const COLUMNS := 4
## Atlas colours that BA decision Q5 and the architect plan fix.
const PLACEHOLDER := "#808080"
const SPARE := "#3A3F47"


static func ids() -> Array[StringName]:
	return IDS.duplicate()


static func has_row(id: StringName) -> bool:
	return ROWS.has(id)


static func row(id: StringName) -> Dictionary:
	return ROWS.get(id, {})


static func adult_cm(id: StringName) -> float:
	return float(row(id).get("adult_cm", -1.0))


static func atlas_row(id: StringName) -> int:
	return int(row(id).get("atlas_row", -1))


static func total_units(id: StringName) -> Vector2:
	return row(id).get("total_units", Vector2(-1.0, -1.0))


static func latin(id: StringName) -> String:
	return str(row(id).get("latin", ""))


## The named checks of a species; `kind` "" gives all of them.
static func checks(id: StringName, kind: String = "") -> Array:
	var result: Array = []
	for entry: Dictionary in row(id).get("checks", []):
		if kind.is_empty() or entry["kind"] == kind:
			result.append(entry)
	return result


## The check names of the whole table, with the species they belong to.
static func check_names() -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for id: StringName in IDS:
		for entry: Dictionary in checks(id):
			names.append(str(entry["name"]))
	return names


## "" when `keys` (the key set of a value table of a catalog test) equals the table ids, else the
## difference. A missing row or a row too many in a catalog table is caught here.
static func guard_failures(keys: Array) -> String:
	var wanted: Dictionary = {}
	for id: StringName in IDS:
		wanted[str(id)] = true
	var found: Dictionary = {}
	for key: Variant in keys:
		found[str(key)] = true
	var problems: PackedStringArray = PackedStringArray()
	for id: String in wanted:
		if not found.has(id):
			problems.append("the value table has no row for %s" % id)
	for id: String in found:
		if not wanted.has(id):
			problems.append(
				"the value table has a row for %s, which is not in the species table" % id
			)
	return "; ".join(problems)


# --- the atlas layout (ADR 0013 rule 13), written out here so the tests do not read the tools ---


## Top-left pixel and size (in pixels) of the atlas cell of a species column (0 back, 1 flank,
## 2 belly, 3 fin): a 16 px cell for atlas rows 0 to 2, a 2 px sub-cell for rows 3 and up.
static func cell_rect(atlas_row_value: int, column: int) -> Rect2i:
	if atlas_row_value < 3:
		return Rect2i(column * CELL_PX, atlas_row_value * CELL_PX, CELL_PX, CELL_PX)
	var slot: int = atlas_row_value - 3
	return Rect2i(
		SLOT_ORIGIN.x + SUB_PX * (4 * (slot % 2) + column),
		SLOT_ORIGIN.y + SUB_PX * (slot >> 1),
		SUB_PX,
		SUB_PX
	)


## The Godot UV2 of the centre of a cell rectangle: Godot UV2 row = PNG row.
static func uv2_of(rect: Rect2i) -> Vector2:
	var centre: Vector2 = Vector2(rect.position) + Vector2(rect.size) * 0.5
	return centre / float(ATLAS_SIZE)


static func eye_rect() -> Rect2i:
	return Rect2i(EYE_CELL.x * CELL_PX, EYE_CELL.y * CELL_PX, CELL_PX, CELL_PX)


## The four cell centres (back, flank, belly, fin) of a species plus the eye cell centre.
static func own_centres(id: StringName) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for column: int in COLUMNS:
		result.append(uv2_of(cell_rect(atlas_row(id), column)))
	result.append(uv2_of(eye_rect()))
	return result
