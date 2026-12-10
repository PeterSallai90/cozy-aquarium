"""Species mode of generate_fish.py (#34, #179): geometry, mask and palette atlas of the species.

Pure Python (no bpy), so every number here is deterministic and can be checked outside Blender.
generate_fish.py imports this module only for ``--species <id>`` and ``--all``; the proof fish of
#21 never touches it, so the proof outputs stay byte-identical. The geometry and pattern kinds of
#179 (``disc`` and ``eel`` bodies, ``fan`` and ``flowing`` caudal fins, ``flowing`` median fins,
the ``bands`` pattern), of #180 (the ``lateral_stripes``, ``wedge_patch`` and ``nose_tail_bars``
patterns) and of #181 (the ``tail_spot`` and ``plain`` patterns) live in ``fish_kinds.py`` and
are reached by dispatch; the #34 builders here keep their numeric path, so the earlier species
stay byte-identical.

Conventions are those of generate_fish.py and docs/art-style.md ("Generator conventions"): glTF
frame (+X left of the fish, +Y up, +Z front), unit standard length, origin at the centre of the
bounding box of the body without fins, smooth normals, single-layer double-sided fins on the
``fin`` material, UV0 unwrap plus UV1 palette lookup, vertex colour alpha 1 on fins and 0 on the
body. Positions along the body use ``s`` from the tail base (0) to the snout (1) inside the body
classes; parameter files and the mask rules use the distance from the snout (``*_sl`` keys named
``..._from_snout`` or ``..._front``/``..._back``), which is ``1 - s``.

Mask (ADR 0013 rule 4; technical plan of #34, section 1): 256 x 256 RGBA8, sampled with UV0.
R and G are pattern regions (coverage from 2 x 2 subsamples, so the edge is soft by at most one
texel), B holds the eye bands written hard (0 none, 85 pupil, 170 iris ring, 255 painted dot),
A marks the tintable body (0 or 255): every body texel, minus the R region where the parameter
file asks for it (the neon stripe stays blue-green under a variant tint), and minus the G region
where the pattern holds ``tint_excludes_pattern_g`` true (#180 D3, the red head of the rummy-nose
tetra; only the ``nose_tail_bars`` kind has the key). Eye islands and fin islands have A = 0.

Parameter file (#179): a JSON object with the keys of ``FILE_KEYS``: ``atlas_row`` and
``tint_excludes_pattern_r``, the shared objects ``eye``, ``adipose``, ``pectoral``, ``pelvic`` and
``barbel`` (``SHARED_SCHEMAS``), and the objects ``body``, ``caudal``, ``median`` and ``pattern``,
each with a ``kind`` that selects its keys (``KIND_SCHEMAS``). Unknown, missing or out-of-range
keys and unknown kinds raise ``GeneratorError`` with a message that names the file, the dotted key
path (for example ``caudal.kind`` or ``body.body_depth_sl``) and the allowed kinds or keys. The
loader flattens the groups into the one dictionary the builders read. Each species file stores the
"must stay recognisable" numbers as named values (body depth, fin reach, barbels, stripe extents).

Atlas (ADR 0013 rules 13 and 14): 64 x 64 px. Rows 0..2 of the #34 grid of 4 x 4 cells of 16 px
are the three #34 species; cell (0, 3) is the shared eye, (2, 3) and (3, 3) stay spare. Cell (1, 3)
is a sub-grid of 8 x 8 cells of 2 x 2 px holding 16 slots of 4 sub-cells (back, flank, belly,
fin); species atlas row ``3 + k`` is slot ``k``, whose sub-cell of column ``c`` starts at pixel
``x = 16 + 2 * (4 * (k % 2) + c)``, ``y = 48 + 2 * (k // 2)``. UV2 is the centre of that rectangle.
"""

from __future__ import annotations

import json
import math
import struct
import zlib
from collections.abc import Callable
from pathlib import Path
from dataclasses import dataclass

import generate_fish as base

GeneratorError = base.GeneratorError
Vec = tuple[float, float, float]

SPECIES_IDS = (
    "neon_tetra",
    "angelfish",
    "bronze_corydoras",
    "guppy",
    "betta",
    "discus",
    "kuhli_loach",
    "zebra_danio",
    "harlequin_rasbora",
    "rummy_nose_tetra",
    "cherry_barb",
    "platy",
    "honey_gourami",
    "otocinclus",
    "goldfish",
)
ATLAS_NAME = "fish_palette_atlas.png"
MASK_SUFFIX = "_mask.png"
MASK_SIZE = 256

# --- shared fish palette atlas: 4 x 4 cells of 16 px, row 0 at the top (sRGB hex) ---
# One row per species (columns: back, flank, belly, fin); row 3 holds the eye and spare cells.
FISH_ATLAS_PALETTE: tuple[tuple[int, ...], ...] = (
    # neon tetra: olive back, silver flank, silver-white belly, clear pale fin
    (0x4E5A48, 0xB4C2C4, 0xECEFEC, 0xDCE3E4),
    # angelfish: warm silver back, silver flank, pearl belly, smoky silver fin
    (0xBDC1B8, 0xD0D6D4, 0xEDEEE8, 0xC8CFCF),
    # bronze corydoras: dark bronze-olive back, bronze flank, cream-pink belly, pale tan fin
    (0x5C5233, 0x9A7A4B, 0xE4C8B2, 0xD2C3A3),
    # eye (darkest cell), spare dark, spare mid, spare light
    (0x14161A, 0x3A3F47, 0x8A929C, 0xF4F1EA),
)
COLUMN_BACK = 0
COLUMN_FLANK = 1
COLUMN_BELLY = 2
COLUMN_FIN = 3
CELL_EYE = (0, 3)
LEGACY_ROWS = 3  # atlas rows 0..2 are the 16 px cells of the #34 species

# --- ADR 0013 rule 13: cell (1, 3) holds 16 species slots of 4 sub-cells of 2 x 2 px ---
ATLAS_PX = 64
SLOT_ORIGIN = (16, 48)
SUB_PX = 2
SLOT_COUNT = 16
SPARE = 0x3A3F47  # the old colour of cell (1, 3)
# One entry per slot (columns: back, flank, belly, fin). Slots 0..3 are the guppy, betta, discus
# and kuhli loach (atlas rows 3..6), slots 4..7 the zebra danio, harlequin rasbora, rummy-nose
# tetra and cherry barb (#180, rows 7..10), slots 8..11 the species of #181 (rows 11..14),
# slots 12..15 spare.
# The flank of a species is its colour variant 0 (issue #179, Realism notes); back, belly and fin
# are darker, lighter and fin shades of it (back about 0.78 x the flank, belly 0.3 to 0.4 of the
# way to white).
SLOT_PALETTE: tuple[tuple[int, int, int, int], ...] = (
    # guppy (variant 0 silver-grey #B5BCB0): grey-olive back, silver-grey flank, pale belly,
    # clear pale grey fin (the tail colour is mask R)
    (0x8F978B, 0xB5BCB0, 0xDDE1D8, 0xC3CBC6),
    # betta (variant 0 deep red #B3262E): dark red back, deep red flank, lighter red belly,
    # deep red fin
    (0x8A1A22, 0xB3262E, 0xC4444A, 0xA8222C),
    # discus (variant 0 brown-orange wild form #B07A45): darker brown back, brown-orange flank,
    # lighter tan belly, brown fin (the dark bars are mask R, outside the tint)
    (0x895F36, 0xB07A45, 0xC8A27D, 0xA2703F),
    # kuhli loach (variant 0 salmon pink #D9916F): darker salmon back, salmon pink flank, pale
    # belly, pale near-opaque fin (the dark bands and head cap are mask R, outside the tint)
    (0xA97157, 0xD9916F, 0xE8BDA9, 0xE1A78C),
    # #180 (the flank is colour variant 0 of the issue's Realism notes; the stripes, the triangle,
    # the red head and the tail bars are mask regions outside the tint):
    # zebra danio (variant 0 pale gold-silver #D6C58A): olive-gold back, pale gold-silver flank,
    # cream belly, clear pale gold fin
    (0xA79A6C, 0xD6C58A, 0xE4D9B3, 0xDED1A1),
    # harlequin rasbora (variant 0 copper #D4824A): darker copper back, copper flank, pale peach
    # belly, clear pale orange fin
    (0xA5653A, 0xD4824A, 0xE3AE89, 0xDA9565),
    # rummy-nose tetra (variant 0 pale olive silver #B9B98A): olive back, pale olive silver flank,
    # silver-cream belly, clear pale silver fin (the tail bars are mask R)
    (0x90906C, 0xB9B98A, 0xD2D2B3, 0xCFD1BC),
    # cherry barb (variant 0 cherry red #D9444A): dark cherry back, cherry red flank, pink-red
    # belly, tinted red near-opaque fin
    (0xA9353A, 0xD9444A, 0xE47C80, 0xC43C44),
    # #181 (the flank is colour variant 0 of the issue's Realism notes; back 0.78 x the flank,
    # belly 0.35 of the way to white, 0.4 for the pale otocinclus belly, fin 0.15 of the way to
    # white; the platy spot and the otocinclus stripe are mask R outside the tint):
    # platy (variant 0 sunset orange #E2693A): rust back, sunset orange flank, pale peach belly,
    # clear light orange fin
    (0xB0522D, 0xE2693A, 0xEC9E7F, 0xE68058),
    # honey gourami (variant 0 honey tan #CFA05A): darker honey back, honey tan flank, pale honey
    # belly, clear light honey fin
    (0xA17D46, 0xCFA05A, 0xE0C194, 0xD6AE73),
    # otocinclus (variant 0 sandy tan #B7A47A): olive-brown back, sandy tan flank, pale cream
    # belly, clear light tan fin (the lateral stripe is mask R)
    (0x8F805F, 0xB7A47A, 0xD4C8AF, 0xC2B28E),
    # goldfish (variant 0 orange #F28A1F): dark orange back, orange flank, light orange belly,
    # clear light orange fin
    (0xBD6C18, 0xF28A1F, 0xF7B36D, 0xF49C41),
    *((SPARE,) * 4 for _ in range(SLOT_COUNT - 12)),
)


@dataclass(frozen=True)
class SubCell:
    """A 2 x 2 px sub-cell of the slot grid (atlas rows 3..14); the #34 cells stay (column, row).

    Not a tuple on purpose: ``SubCell(0, 3)`` must never compare equal to the eye cell ``(0, 3)``.
    """

    slot: int
    column: int


Cell = tuple[int, int] | SubCell  # a #34 cell (column, row) or a rule 13 sub-cell


def slot_pixel(slot: int, column: int) -> tuple[int, int]:
    """Top-left PNG pixel of the sub-cell of ``slot`` (0..15) and ``column`` (0..3)."""
    return (
        SLOT_ORIGIN[0] + SUB_PX * (4 * (slot % 2) + column),
        SLOT_ORIGIN[1] + SUB_PX * (slot // 2),
    )


def species_cell_uv(cell: Cell) -> tuple[float, float]:
    """Blender UV1 of a cell or sub-cell centre (the exporter flips V: Godot UV2 row = PNG row).

    The #34 cells and the eye cell go through ``generate_fish.cell_uv`` unchanged, so the UV1 of
    the three earlier species is the same float as before.
    """
    if isinstance(cell, SubCell):
        x, y = slot_pixel(cell.slot, cell.column)
        return ((x + 0.5 * SUB_PX) / ATLAS_PX, 1.0 - (y + 0.5 * SUB_PX) / ATLAS_PX)
    return base.cell_uv(cell)


BACK_FROM = 0.6  # sin of the ring segment mid-angle at or above which a face is "back"
BELLY_BELOW = -0.4  # below this it is "belly"; in between "flank"

# --- fixed construction constants (not species knobs) ---
POLE_PROBE = 0.05
EYE_BULGE = 0.32
EYE_RING_RADII = (0.55, 0.9, 1.0)
EYE_RIM_SINK = 0.010
EYE_SEGMENTS = 14
EYE_UV_RADIUS = 0.07
EYE_UV_CENTRES = ((0.10, 0.76), (0.27, 0.76))  # Blender UV of the right (+X) and left eye
EYE_ISLAND_MARGIN = 1.08  # island radius in eye radii: covers the rim ring with a texel to spare
CAUDAL_ROOT_INSET = 0.03
FIN_ROOT_SINK = 0.012
PECTORAL_ROOT_SINK = 0.012
PECTORAL_HALF_WIDTH = (0.14, 0.20, 0.23, 0.19, 0.06)
PELVIC_ROOT_SINK = 0.006
BARBEL_ROOT_SINK = 0.006
BARBEL_ROWS = 4
BODY_UV_V0 = 0.02
BODY_UV_V_SPAN = 0.6

# Fin UV islands, Blender UV boxes (u0, v0, u1, v1): non-overlapping, at least 5 texels apart and
# clear of the body rectangle (v 0.02 .. 0.62) and the eye islands (u below 0.35).
FIN_UV_BOXES: dict[str, tuple[float, float, float, float]] = {
    "caudal": (0.37, 0.66, 0.52, 0.98),
    "dorsal": (0.54, 0.82, 0.80, 0.98),
    "anal": (0.54, 0.66, 0.80, 0.80),
    "adipose": (0.82, 0.92, 0.88, 0.98),
    "pectoral_right": (0.82, 0.66, 0.88, 0.76),
    "pectoral_left": (0.82, 0.78, 0.88, 0.89),
    "pelvic_right": (0.90, 0.66, 0.94, 0.80),
    "pelvic_left": (0.95, 0.66, 0.99, 0.80),
    "barbel_0": (0.900, 0.82, 0.918, 0.98),
    "barbel_1": (0.925, 0.82, 0.943, 0.98),
    "barbel_2": (0.950, 0.82, 0.968, 0.98),
    "barbel_3": (0.975, 0.82, 0.993, 0.98),
    # #179, appended (the boxes above keep their values): the third barbel pair above the eyes,
    # the flowing dorsal and anal fins, and the wide caudal island of a fan or flowing tail, used
    # only beside flowing median fins (beside the swept fins it keeps the "caudal" box).
    "barbel_4": (0.020, 0.86, 0.038, 0.99),
    "barbel_5": (0.045, 0.86, 0.063, 0.99),
    "dorsal_flowing": (0.58, 0.82, 0.80, 0.99),
    "anal_flowing": (0.58, 0.64, 0.80, 0.80),
    "caudal_wide": (0.37, 0.64, 0.56, 0.99),
}

# --- parameter schema (#179: grouped by part; four groups choose their keys by a kind) ---
# ("float", low, high), ("int", low, high), ("bool",), ("floats", count_low, count_high, low, high)
Spec = tuple
TOP_SCHEMA: dict[str, Spec] = {
    # row of the species in the shared atlas: 0..2 the #34 cells, 3..14 the slots of rule 13
    "atlas_row": ("int", 0, 14),
    # variant tint: keep the R region out of the alpha body region
    "tint_excludes_pattern_r": ("bool",),
}
# Groups without a kind (the same keys for every species).
SHARED_SCHEMAS: dict[str, dict[str, Spec]] = {
    # eye: B bands of the mask; the iris ring is the angelfish feature
    "eye": {
        "eye_diameter_sl": ("float", 0.05, 0.16),
        "eye_from_snout_sl": ("float", 0.04, 0.25),
        "eye_angle": ("float", -0.5, 1.2),
        "eye_iris_ring": ("bool",),
        "eye_pupil_of_eye": ("float", 0.3, 1.0),
        "eye_dot_of_eye": ("float", 0.12, 0.30),
        "eye_dot_offset": ("float", 0.0, 0.6),
        "eye_dot_angle_deg": ("float", 0.0, 360.0),
    },
    # adipose fin (height 0: none)
    "adipose": {
        "adipose_front_sl": ("float", 0.5, 0.95),
        "adipose_back_sl": ("float", 0.55, 0.98),
        "adipose_height_sl": ("float", 0.0, 0.10),
    },
    "pectoral": {
        "pectoral_length_sl": ("float", 0.08, 0.30),
        "pectoral_angle": ("float", -1.4, 0.5),
        "pectoral_behind_head_sl": ("float", 0.0, 0.10),
        "pectoral_spread": ("float", 0.0, 1.5),
        "pectoral_droop": ("float", -1.0, 0.5),
        "pectoral_width": ("float", 0.5, 2.0),
    },
    # pelvic fins (angelfish: long filaments)
    "pelvic": {
        "pelvic_from_snout_sl": ("float", 0.20, 0.70),
        "pelvic_length_sl": ("float", 0.03, 0.70),
        "pelvic_root_width_sl": ("float", 0.005, 0.10),
        "pelvic_tip_width_sl": ("float", 0.002, 0.08),
        "pelvic_x_sl": ("float", 0.005, 0.08),
        "pelvic_down_deg": ("float", 0.0, 90.0),
        "pelvic_out_deg": ("float", 0.0, 60.0),
        "pelvic_curl_sl": ("float", 0.0, 0.20),
        "pelvic_rows": ("int", 2, 12),
    },
    # barbels: thin double-sided strips at the chin, one x offset per pair (0..3 pairs, #179)
    "barbel": {
        "barbel_pairs": ("int", 0, 3),
        "barbel_length_sl": ("float", 0.03, 0.12),
        "barbel_from_snout_sl": ("float", 0.0, 0.12),
        "barbel_x_sl": ("floats", 2, 3, 0.005, 0.08),
        "barbel_root_width_sl": ("float", 0.004, 0.03),
        "barbel_down_deg": ("float", 0.0, 90.0),
        "barbel_out_deg": ("float", 0.0, 80.0),
    },
}
_LOFT_BODY: dict[str, Spec] = {
    # body outline: depth and width are the bounding box of the body without fins
    "body_depth_sl": ("float", 0.15, 0.85),
    "body_width_sl": ("float", 0.08, 0.30),
    "dorsal_share": ("float", 0.25, 0.80),
    "side_level": ("float", 0.20, 0.80),
    "section_exponent_top": ("float", 1.5, 5.0),
    "section_exponent_belly": ("float", 1.5, 8.0),
    "top_peduncle": ("float", 0.05, 1.0),
    "top_rise_from": ("float", 0.0, 0.5),
    "top_peak_from": ("float", 0.1, 0.9),
    "top_peak_to": ("float", 0.1, 0.95),
    "top_snout": ("float", 0.0, 1.0),
    "top_snout_curve": ("float", 0.5, 3.0),
    "belly_peduncle": ("float", 0.05, 1.0),
    "belly_rise_from": ("float", 0.0, 0.5),
    "belly_peak_from": ("float", 0.1, 0.9),
    "belly_peak_to": ("float", 0.1, 0.95),
    "belly_snout": ("float", 0.0, 1.0),
    "belly_snout_curve": ("float", 0.5, 3.0),
    "width_peduncle": ("float", 0.05, 1.0),
    "width_rise_from": ("float", 0.0, 0.5),
    "width_peak_from": ("float", 0.1, 0.9),
    "width_peak_to": ("float", 0.1, 0.95),
    "width_snout": ("float", 0.0, 1.0),
    "width_snout_curve": ("float", 0.5, 3.0),
    "head_length_sl": ("float", 0.15, 0.40),
    "nose_cap_sl": ("float", 0.03, 0.25),
    "tail_cap_sl": ("float", 0.01, 0.08),
    "body_ring_count": ("int", 8, 48),
    "body_ring_segments": ("int", 8, 32),
}
_DISC_BODY: dict[str, Spec] = {
    # a deep, round, laterally flat body (discus); the side outline is a superellipse
    "body_depth_sl": ("float", 0.50, 1.20),
    "body_width_sl": ("float", 0.08, 0.35),
    "dorsal_share": ("float", 0.25, 0.80),
    "side_level": ("float", 0.20, 0.80),
    "section_exponent_top": ("float", 1.5, 5.0),
    "section_exponent_belly": ("float", 1.5, 8.0),
    "disc_peak_at": ("float", 0.30, 0.75),  # deepest point, share of the length from the tail
    "disc_roundness": ("float", 1.2, 4.0),  # superellipse exponent of the outline (2: ellipse)
    "peduncle_length_sl": ("float", 0.0, 0.25),  # straight peduncle before the disc starts
    "peduncle_share": ("float", 0.05, 0.60),  # peduncle depth, share of the depth
    "snout_share": ("float", 0.0, 0.80),  # depth at the snout before the nose cap closes it
    "width_peduncle": ("float", 0.05, 1.0),
    "width_snout": ("float", 0.0, 1.0),
    "width_roundness": ("float", 1.2, 4.0),
    "head_length_sl": ("float", 0.10, 0.40),
    "nose_cap_sl": ("float", 0.03, 0.25),
    "tail_cap_sl": ("float", 0.01, 0.08),
    "body_ring_count": ("int", 8, 48),
    "body_ring_segments": ("int", 8, 32),
}
_EEL_BODY: dict[str, Spec] = {
    # a long, slender, nearly round body (kuhli loach): a plateau with tapered head and tail
    "body_depth_sl": ("float", 0.04, 0.25),
    "body_width_sl": ("float", 0.04, 0.25),
    "dorsal_share": ("float", 0.25, 0.80),
    "side_level": ("float", 0.20, 0.80),
    "section_exponent_top": ("float", 1.5, 5.0),
    "section_exponent_belly": ("float", 1.5, 8.0),
    "head_taper_sl": ("float", 0.03, 0.40),  # from the snout back to the full depth
    "tail_taper_sl": ("float", 0.03, 0.60),  # from the tail base forward to the full depth
    "peduncle_share": ("float", 0.05, 1.0),
    "snout_share": ("float", 0.0, 1.0),
    "snout_curve": ("float", 0.5, 3.0),
    "width_peduncle": ("float", 0.05, 1.0),
    "width_snout": ("float", 0.0, 1.0),
    "head_length_sl": ("float", 0.05, 0.40),
    "nose_cap_sl": ("float", 0.01, 0.25),
    "tail_cap_sl": ("float", 0.005, 0.08),
    "ring_end_density": ("float", 0.0, 1.0),  # 0: evenly spaced rings, 1: cosine spacing
    "body_ring_count": ("int", 8, 64),
    "body_ring_segments": ("int", 8, 32),
}
_FORKED_CAUDAL: dict[str, Spec] = {
    "caudal_length_sl": ("float", 0.15, 0.45),
    "caudal_fork_depth_sl": ("float", 0.0, 0.20),
    "caudal_spread_sl": ("float", 0.05, 0.40),
    "caudal_lobe_curve": ("float", 0.5, 3.0),
    "caudal_columns": ("int", 4, 16),
    "caudal_rows": ("int", 2, 8),
}
_FAN_CAUDAL: dict[str, Spec] = {
    # a broad delta or fan tail (guppy), down to a short rounded fin (discus) or the thin fin
    # fold of the kuhli loach: narrow root, wide straight or rounded trailing edge
    "caudal_length_sl": ("float", 0.03, 1.00),
    "caudal_spread_sl": ("float", 0.05, 0.50),  # half the span at the trailing edge
    "caudal_root_share": ("float", 0.15, 0.50),  # root half-height, share of the root depth
    "caudal_flare": ("float", 0.5, 2.5),  # widening along the fin (1: straight delta)
    "caudal_corner_pull": ("float", -0.3, 0.6),  # corners shorter (+) or longer (-)
    "caudal_edge_curve": ("float", 0.5, 4.0),
    "caudal_tilt_sl": ("float", -0.20, 0.20),  # lift of the trailing edge centre
    # mask R on the tail (guppy tail colour): the rear share of the fin length, 0 for none
    "caudal_pattern_share": ("float", 0.0, 1.0),
    "caudal_columns": ("int", 4, 24),
    "caudal_rows": ("int", 2, 12),
}
_FLOWING_CAUDAL: dict[str, Spec] = {
    # a long, soft, drooping veil (betta): the fan plus sag, lateral folds and a wavy edge
    **_FAN_CAUDAL,
    "caudal_length_sl": ("float", 0.30, 1.10),
    "caudal_spread_sl": ("float", 0.10, 0.60),
    "caudal_droop_sl": ("float", 0.0, 0.40),
    "caudal_fold_sl": ("float", 0.0, 0.05),
    "caudal_folds": ("int", 0, 8),
    "caudal_scallop_sl": ("float", 0.0, 0.08),
    "caudal_scallops": ("int", 0, 12),
}
_SWEPT_MEDIAN: dict[str, Spec] = {
    # dorsal fin (tip height is its reach above the highest point of the body)
    "dorsal_front_sl": ("float", 0.15, 0.80),
    "dorsal_back_sl": ("float", 0.20, 0.98),
    "dorsal_reach_sl": ("float", 0.05, 0.60),
    "dorsal_tip_back_sl": ("float", 0.0, 0.80),
    "dorsal_rear_height_sl": ("float", 0.0, 0.40),
    "dorsal_rear_back_sl": ("float", 0.0, 0.30),
    "dorsal_edge_sag": ("float", 0.0, 0.40),
    "dorsal_columns": ("int", 3, 12),
    "dorsal_rows": ("int", 2, 8),
    # anal fin (tip depth is its reach below the lowest point of the body)
    "anal_front_sl": ("float", 0.20, 0.90),
    "anal_back_sl": ("float", 0.30, 0.98),
    "anal_reach_sl": ("float", 0.01, 0.60),
    "anal_tip_back_sl": ("float", 0.0, 0.80),
    "anal_rear_height_sl": ("float", 0.0, 0.40),
    "anal_rear_back_sl": ("float", 0.0, 0.30),
    "anal_edge_sag": ("float", 0.0, 0.40),
    "anal_columns": ("int", 3, 12),
    "anal_rows": ("int", 2, 8),
}


def _flowing_fin(fin: str) -> dict[str, Spec]:
    """A long soft median fin whose trailing tip streams behind its base (betta, guppy), or a low
    fringe that follows the body outline (discus)."""
    return {
        f"{fin}_front_sl": ("float", 0.10, 0.95),
        f"{fin}_back_sl": ("float", 0.20, 1.00),
        f"{fin}_reach_sl": ("float", 0.01, 0.80),  # height above the local outline at the front
        f"{fin}_rake_sl": ("float", 0.0, 0.40),  # the front tip leans back by this much
        f"{fin}_rear_reach_sl": ("float", 0.0, 0.80),  # height of the trailing tip
        f"{fin}_trail_sl": ("float", 0.0, 0.80),  # the trailing tip streams behind the base end
        f"{fin}_fullness": ("float", -0.30, 0.60),  # outward bulge of the free edge
        # 0: the free edge is the curve above; 1: it follows the body outline at the reach heights
        # (the low fringe of the discus along its round back and belly)
        f"{fin}_follow": ("float", 0.0, 1.0),
        f"{fin}_fold_sl": ("float", 0.0, 0.04),
        f"{fin}_folds": ("int", 0, 8),
        f"{fin}_columns": ("int", 3, 24),
        f"{fin}_rows": ("int", 2, 12),
    }


KIND_SCHEMAS: dict[str, dict[str, dict[str, Spec]]] = {
    "body": {"loft": _LOFT_BODY, "disc": _DISC_BODY, "eel": _EEL_BODY},
    "caudal": {"forked": _FORKED_CAUDAL, "fan": _FAN_CAUDAL, "flowing": _FLOWING_CAUDAL},
    "median": {
        "swept": _SWEPT_MEDIAN,
        "flowing": {**_flowing_fin("dorsal"), **_flowing_fin("anal")},
    },
    "pattern": {
        # neon tetra: blue-green stripe (R) above the red lower half in the rear half only (G)
        "neon_stripe": {
            "stripe_from_sl": ("float", 0.0, 0.5),
            "stripe_to_sl": ("float", 0.5, 1.0),
            "stripe_width_sl": ("float", 0.03, 0.20),
            "stripe_back_margin": ("float", 0.0, 0.5),
            "red_from_sl": ("float", 0.2, 0.9),
            "red_top_share": ("float", 0.2, 0.7),
            "red_slant_sl": ("float", 0.0, 0.2),
        },
        # angelfish, discus: dark vertical bars (R), optionally continued into dorsal and anal
        "vertical_bars": {
            "bar_centres_sl": ("floats", 1, 9, 0.0, 1.0),
            "bar_width_sl": ("float", 0.03, 0.15),
            "bar_slant": ("float", -0.5, 0.5),
            "bars_on_fins": ("bool",),
        },
        # corydoras: metallic flank patch (R) and the head patch on the gill cover (G)
        "flank_patch": {
            "patch_from_sl": ("float", 0.1, 0.6),
            "patch_to_sl": ("float", 0.5, 1.0),
            "patch_centre_share": ("float", 0.1, 0.9),
            "patch_half_share": ("float", 0.05, 0.5),
            "head_patch_centre_sl": ("float", 0.05, 0.4),
            "head_patch_radius_sl": ("float", 0.02, 0.2),
            "head_patch_share": ("float", 0.1, 0.9),
            "head_patch_half_share": ("float", 0.05, 0.5),
        },
        # kuhli loach: evenly spaced dark saddles (R) over the back and down the flanks
        "bands": {
            "band_count": ("int", 3, 20),
            "band_from_sl": ("float", 0.0, 0.5),
            "band_to_sl": ("float", 0.5, 1.0),
            "band_width_share": ("float", 0.15, 0.90),  # band width, share of the spacing
            "band_down_share": ("float", 0.20, 1.0),  # reach down the flank, share of the depth
            "band_slant": ("float", -0.5, 0.5),
            "head_cap_sl": ("float", 0.0, 0.25),  # dark cap on the head top (0: none)
            "bands_on_fins": ("bool",),
        },
        # zebra danio (5), cherry barb (1): dark stripes (R) along the body; each sits at a share
        # of the local body depth (0 belly, 1 back), so it follows the outline to the peduncle
        "lateral_stripes": {
            "stripe_count": ("int", 1, 9),
            "stripe_from_sl": ("float", 0.0, 0.6),  # front end, from the snout
            "stripe_to_sl": ("float", 0.4, 1.0),  # rear end (1.0: the tail base)
            "stripe_bottom_share": ("float", 0.0, 1.0),  # the band of the depth the set uses
            "stripe_top_share": ("float", 0.0, 1.0),
            "stripe_width_share": ("float", 0.1, 1.0),  # stripe width, share of the spacing
            "stripes_on_caudal": ("bool",),  # continue the set onto a forked caudal fin
        },
        # harlequin rasbora: a dark triangle (R) on both flanks; its front edge is a vertical span
        # of the local depth, its apex points towards the tail
        "wedge_patch": {
            "wedge_front_sl": ("float", 0.2, 0.8),  # front edge, from the snout
            "wedge_low_share": ("float", 0.0, 1.0),  # front edge, share of the local depth
            "wedge_high_share": ("float", 0.0, 1.0),
            "wedge_apex_sl": ("float", 0.5, 1.0),  # apex, from the snout (1.0: the tail base)
            "wedge_apex_share": ("float", 0.0, 1.0),
        },
        # rummy-nose tetra: the red head (G) and dark bars (R) along the rays of a forked caudal
        # fin; the middle bar may start on the caudal peduncle
        "nose_tail_bars": {
            # rear edge of the red head at the back; at most 0.28 keeps every G texel in the
            # first 0.30 of the body (R11 of #180, PNG rows 95 to 142)
            "head_to_sl": ("float", 0.05, 0.28),
            # lower edge of the red head, a share of the local depth: at the snout (the jaws) and
            # at head_to_sl, linear in between
            "head_low_snout_share": ("float", 0.0, 0.9),
            "head_low_share": ("float", 0.0, 0.9),
            "head_slant_sl": ("float", 0.0, 0.15),  # rear edge: this much shorter at share 0
            "tail_bar_count": ("int", 1, 5),
            "tail_bar_width_share": ("float", 0.1, 1.0),  # bar width, share of the spacing
            "tail_bar_from": ("float", 0.0, 0.9),  # along the fin from the root (0) to the tip (1)
            "tail_bar_to": ("float", 0.1, 1.0),
            "peduncle_bar_sl": ("float", 0.0, 0.30),  # middle bar on the peduncle (0: none)
            # D3: the red head stays out of the variant tint (mask A = 0 where G >= 128)
            "tint_excludes_pattern_g": ("bool",),
        },
        # platy (#181): one dark spot (R) on both flanks near the tail base, an ellipse in the
        # distance from the snout and the share of the local body depth (0 belly, 1 back)
        "tail_spot": {
            "spot_centre_sl": ("float", 0.5, 1.0),  # centre, from the snout (1.0: the tail base)
            "spot_radius_sl": ("float", 0.01, 0.2),  # half its length along the body
            "spot_share": ("float", 0.0, 1.0),  # centre, share of the local depth
            "spot_half_share": ("float", 0.05, 0.6),  # half its height, share of the local depth
        },
        # honey gourami, goldfish (#181): no pattern region (no R, no G); the colour is the atlas
        # slot and the variant tint, the recognisable features are geometry
        "plain": {},
    },
}
# Key order of a parameter file; the groups with a kind are body, caudal, median and pattern.
FILE_KEYS = (
    "atlas_row",
    "tint_excludes_pattern_r",
    "body",
    "eye",
    "caudal",
    "median",
    "adipose",
    "pectoral",
    "pelvic",
    "barbel",
    "pattern",
)


def _check_flat_keys_are_unique() -> None:
    """Every group flattens into one dictionary, so no key may appear in two groups."""
    owner: dict[str, str] = {key: "top" for key in TOP_SCHEMA}
    groups = {name: [schema] for name, schema in SHARED_SCHEMAS.items()}
    groups.update({name: list(kinds.values()) for name, kinds in KIND_SCHEMAS.items()})
    for group, schemas in groups.items():
        for key in sorted({key for schema in schemas for key in schema}):
            if owner.setdefault(key, group) != group:
                raise RuntimeError(f"schema key {key} is in {owner[key]} and in {group}")
    if set(FILE_KEYS) != set(TOP_SCHEMA) | set(SHARED_SCHEMAS) | set(KIND_SCHEMAS):
        raise RuntimeError("FILE_KEYS does not match the schema groups")


_check_flat_keys_are_unique()


class _Loader:
    """Validation of one parameter file; every message names the file and the dotted key path."""

    def __init__(self, path: Path) -> None:
        self.path = path

    def fail(self, text: str) -> GeneratorError:
        return GeneratorError(f"{self.path}: {text}")

    def value(self, key: str, spec: Spec, value: object) -> object:
        kind = spec[0]
        if kind == "bool":
            if not isinstance(value, bool):
                raise self.fail(f"parameter {key}: must be true or false, got {value!r}")
            return value
        if kind == "floats":
            _, count_low, count_high, low, high = spec
            if not isinstance(value, list) or not count_low <= len(value) <= count_high:
                raise self.fail(
                    f"parameter {key}: must be a list of {count_low} to {count_high} numbers"
                )
            return [self.value(f"{key}[{i}]", ("float", low, high), v) for i, v in enumerate(value)]
        low, high = spec[1], spec[2]
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            raise self.fail(f"parameter {key}: must be a number, got {value!r}")
        if kind == "int" and not isinstance(value, int):
            raise self.fail(f"parameter {key}: must be an integer, got {value!r}")
        if not low <= value <= high:
            raise self.fail(f"parameter {key}: {value!r} is outside {low} .. {high}")
        return value if kind == "int" else float(value)

    def table(self, prefix: str, label: str, data: dict, schema: dict[str, Spec]) -> dict:
        """Check the keys of one object against ``schema``; ``prefix`` is its dotted path."""
        unknown = sorted(set(data) - set(schema))
        if unknown:
            names = ", ".join(prefix + key for key in unknown)
            raise self.fail(f"unknown key {names}; allowed keys of {label}: {', '.join(schema)}")
        missing = [prefix + key for key in schema if key not in data]
        if missing:
            raise self.fail(f"missing key {', '.join(missing)}")
        return {key: self.value(prefix + key, schema[key], data[key]) for key in schema}

    def group(self, name: str, data: object) -> tuple[str | None, dict]:
        """One group object; the groups with a kind pick their schema by ``kind``."""
        kinds = KIND_SCHEMAS.get(name)
        allowed = f"; allowed kinds: {', '.join(kinds)}" if kinds else ""
        if not isinstance(data, dict):
            raise self.fail(f"key {name} must be an object{allowed}")
        if kinds is None:
            return None, self.table(f"{name}.", name, data, SHARED_SCHEMAS[name])
        rest = dict(data)
        if "kind" not in rest:
            raise self.fail(f"missing key {name}.kind{allowed}")
        kind = rest.pop("kind")
        if not isinstance(kind, str) or kind not in kinds:
            raise self.fail(f"{name}.kind: {kind!r} is unknown{allowed}")
        return kind, self.table(f"{name}.", f"{name} (kind {kind})", rest, kinds[kind])

    def load(self, data: dict) -> dict:
        unknown = sorted(set(data) - set(FILE_KEYS))
        if unknown:
            raise self.fail(
                f"unknown key {', '.join(unknown)}; "
                f"allowed keys of the file: {', '.join(FILE_KEYS)}"
            )
        missing = [key for key in FILE_KEYS if key not in data]
        if missing:
            raise self.fail(f"missing key {', '.join(missing)}")
        params: dict = {key: self.value(key, TOP_SCHEMA[key], data[key]) for key in TOP_SCHEMA}
        for name in FILE_KEYS:
            if name in TOP_SCHEMA:
                continue
            kind, values = self.group(name, data[name])
            if name == "pattern":
                params["pattern"] = {**values, "kind": kind}
                continue
            params.update(values)
            if kind is not None:
                params[f"{name}_kind"] = kind
        self.cross_checks(params)
        return params

    def cross_checks(self, params: dict) -> None:
        if params["body_ring_segments"] % 2:
            raise self.fail("parameter body.body_ring_segments: must be even (mirrored flanks)")
        if params["body_kind"] == "loft":
            for outline in ("top", "belly", "width"):
                if not (
                    params[f"{outline}_rise_from"]
                    < params[f"{outline}_peak_from"]
                    <= params[f"{outline}_peak_to"]
                ):
                    raise self.fail(
                        f"parameter body.{outline}_rise_from < body.{outline}_peak_from <= "
                        f"body.{outline}_peak_to does not hold"
                    )
        for fin in ("dorsal", "anal"):
            if params[f"{fin}_front_sl"] >= params[f"{fin}_back_sl"]:
                raise self.fail(
                    f"parameter median.{fin}_front_sl: must be below median.{fin}_back_sl"
                )
        if params["adipose_front_sl"] >= params["adipose_back_sl"]:
            raise self.fail(
                "parameter adipose.adipose_front_sl: must be below adipose.adipose_back_sl"
            )
        if params["caudal_kind"] == "forked" and (
            params["caudal_fork_depth_sl"] >= params["caudal_length_sl"]
        ):
            raise self.fail(
                "parameter caudal.caudal_fork_depth_sl: must be below caudal.caudal_length_sl"
            )
        if not params["eye_iris_ring"] and params["eye_pupil_of_eye"] != 1.0:
            raise self.fail("parameter eye.eye_pupil_of_eye: must be 1.0 without an iris ring")
        if params["eye_dot_offset"] + params["eye_dot_of_eye"] > params["eye_pupil_of_eye"]:
            raise self.fail("parameter eye.eye_dot_offset: the dot must sit inside the pupil")
        if params["barbel_pairs"] > len(params["barbel_x_sl"]):
            raise self.fail("parameter barbel.barbel_x_sl: needs one value per barbel pair")
        pattern = params["pattern"]
        if pattern["kind"] == "bands" and pattern["band_from_sl"] >= pattern["band_to_sl"]:
            raise self.fail("parameter pattern.band_from_sl: must be below pattern.band_to_sl")
        if pattern["kind"] == "lateral_stripes":
            if pattern["stripe_from_sl"] >= pattern["stripe_to_sl"]:
                raise self.fail(
                    "parameter pattern.stripe_from_sl: must be below pattern.stripe_to_sl"
                )
            if pattern["stripe_bottom_share"] >= pattern["stripe_top_share"]:
                raise self.fail(
                    "parameter pattern.stripe_bottom_share: must be below pattern.stripe_top_share"
                )
            if pattern["stripes_on_caudal"] and params["caudal_kind"] != "forked":
                raise self.fail("parameter pattern.stripes_on_caudal: needs caudal.kind forked")
        if pattern["kind"] == "wedge_patch":
            if pattern["wedge_front_sl"] >= pattern["wedge_apex_sl"]:
                raise self.fail(
                    "parameter pattern.wedge_front_sl: must be below pattern.wedge_apex_sl"
                )
            if pattern["wedge_low_share"] >= pattern["wedge_high_share"]:
                raise self.fail(
                    "parameter pattern.wedge_low_share: must be below pattern.wedge_high_share"
                )
        if pattern["kind"] == "nose_tail_bars":
            if pattern["tail_bar_from"] >= pattern["tail_bar_to"]:
                raise self.fail(
                    "parameter pattern.tail_bar_from: must be below pattern.tail_bar_to"
                )
            if params["caudal_kind"] != "forked":
                raise self.fail("parameter pattern.kind nose_tail_bars: needs caudal.kind forked")
            if pattern["peduncle_bar_sl"] > 0.0 and pattern["tail_bar_count"] % 2 == 0:
                raise self.fail(
                    "parameter pattern.peduncle_bar_sl: needs an odd pattern.tail_bar_count "
                    "(a middle bar)"
                )


def load_species_params(path: Path) -> dict:
    """Read and validate a species parameter file before any Blender work happens.

    Returns one flat dictionary: the keys of every group, ``<group>_kind`` for body, caudal and
    median, and ``pattern`` as its own dictionary with its ``kind`` (the form the builders read).
    """
    if not path.is_file():
        raise GeneratorError(f"parameter file not found: {path}")
    try:
        data = json.loads(
            path.read_text(encoding="utf-8"), object_pairs_hook=base._reject_duplicates
        )
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        raise GeneratorError(f"parameter file is not valid JSON: {path}: {error}") from error
    except GeneratorError as error:
        raise GeneratorError(f"{path}: {error}") from error
    if not isinstance(data, dict):
        raise GeneratorError(f"parameter file must hold a JSON object: {path}")
    return _Loader(path).load(data)


# --- body ---


class SpeciesBody:
    """Ring loft with separate back, belly and width outlines and a flat-bellied option.

    Each outline is a normalised profile: ``peduncle`` at the tail base, a smooth rise from
    ``rise_from`` to the plateau ``peak_from`` .. ``peak_to`` (value 1), then a fall to ``snout`` at
    the snout with the power ``snout_curve``. The back is ``dorsal_share`` of the depth above
    y = 0 and the belly the rest below, so a belly plateau is a straight underside. The widest line
    of a section sits at ``side_level`` of the local depth; the rounded caps at both poles close
    the outlines onto it.
    """

    def __init__(self, p: dict) -> None:
        depth = p["body_depth_sl"]
        self.top_height = depth * p["dorsal_share"]
        self.belly_height = depth - self.top_height
        self.half_width_max = 0.5 * p["body_width_sl"]
        self.side_level = p["side_level"]
        self.exponent_top = 2.0 / p["section_exponent_top"]
        self.exponent_belly = 2.0 / p["section_exponent_belly"]
        self.nose_cap = p["nose_cap_sl"]
        self.tail_cap = p["tail_cap_sl"]
        self.outlines = {
            name: (
                p[f"{name}_peduncle"],
                p[f"{name}_rise_from"],
                p[f"{name}_peak_from"],
                p[f"{name}_peak_to"],
                p[f"{name}_snout"],
                p[f"{name}_snout_curve"],
            )
            for name in ("top", "belly", "width")
        }
        self.segments = int(p["body_ring_segments"])
        count = int(p["body_ring_count"])
        self.rings = [
            0.5 * (1.0 - math.cos(math.pi * i / (count + 1))) for i in range(1, count + 1)
        ]

    def _profile(self, name: str, s: float) -> float:
        peduncle, rise_from, peak_from, peak_to, snout, curve = self.outlines[name]
        if s < peak_from:
            return peduncle + (1.0 - peduncle) * base._smoothstep(
                (s - rise_from) / (peak_from - rise_from)
            )
        if s <= peak_to:
            return 1.0
        t = (s - peak_to) / (1.0 - peak_to)
        return 1.0 - (1.0 - snout) * t**curve

    def _closure(self, s: float) -> float:
        factor = 1.0
        if s < self.tail_cap:
            t = (self.tail_cap - s) / self.tail_cap
            factor *= math.sqrt(max(0.0, 1.0 - t * t))
        start = 1.0 - self.nose_cap
        if s > start:
            t = (s - start) / self.nose_cap
            factor *= math.sqrt(max(0.0, 1.0 - t * t))
        return factor

    def _raw(self, s: float) -> tuple[float, float]:
        return self.top_height * self._profile("top", s), -self.belly_height * self._profile(
            "belly", s
        )

    def centre(self, s: float) -> float:
        top, bottom = self._raw(s)
        return bottom + self.side_level * (top - bottom)

    def top(self, s: float) -> float:
        top, _ = self._raw(s)
        mid = self.centre(s)
        return mid + (top - mid) * self._closure(s)

    def bottom(self, s: float) -> float:
        _, bottom = self._raw(s)
        mid = self.centre(s)
        return mid + (bottom - mid) * self._closure(s)

    def half_width(self, s: float) -> float:
        return self.half_width_max * self._profile("width", s) * self._closure(s)

    def point(self, s: float, phi: float) -> Vec:
        mid = self.centre(s)
        sine = math.sin(phi)
        if sine >= 0.0:
            exponent = self.exponent_top
            y = mid + (self.top(s) - mid) * base._signed_pow(sine, exponent)
        else:
            exponent = self.exponent_belly
            y = mid + (mid - self.bottom(s)) * base._signed_pow(sine, exponent)
        x = self.half_width(s) * base._signed_pow(math.cos(phi), exponent)
        return (x, y, s - 0.5)

    def phi(self, j: int) -> float:
        return math.pi / 2.0 - 2.0 * math.pi * j / self.segments

    def ring_point(self, s: float, j: int) -> Vec:
        half = self.segments // 2
        j %= self.segments
        if j > half:
            x, y, z = self.point(s, self.phi(self.segments - j))
            return (-x, y, z)
        x, y, z = self.point(s, self.phi(j))
        if j in (0, half):
            x = 0.0
        return (x, y, z)

    def axis(self, s: float) -> Vec:
        return (0.0, self.centre(s), s - 0.5)

    def normal(self, s: float, phi: float) -> Vec:
        d = 1e-4
        along_phi = base._sub(self.point(s, phi + d), self.point(s, phi - d))
        along_s = base._sub(self.point(s + d, phi), self.point(s - d, phi))
        n = base._norm(base._cross(along_phi, along_s))
        if base._dot(n, base._sub(self.point(s, phi), self.axis(s))) < 0.0:
            n = base._mul(n, -1.0)
        return n

    def top_max(self) -> float:
        return max(self.top(i / 400.0) for i in range(401))

    def bottom_min(self) -> float:
        return min(self.bottom(i / 400.0) for i in range(401))


class Built:
    """The mesh plus what the mask painter needs: a part name per face and the body frame."""

    def __init__(self, body: SpeciesBody, params: dict) -> None:
        self.data = base.MeshData()
        self.parts: list[str] = []
        self.body = body
        self.params = params
        self.offset: Vec = (0.0, 0.0, 0.0)

    def tag(self, part: str) -> None:
        self.parts.extend([part] * (len(self.data.faces) - len(self.parts)))

    def cell(self, column: int) -> Cell:
        row = int(self.params["atlas_row"])
        if row >= LEGACY_ROWS:
            return SubCell(row - LEGACY_ROWS, column)
        return (column, row)

    def frame_top(self, s_snout: float) -> float:
        return self.body.top(1.0 - s_snout) - self.offset[1]

    def frame_bottom(self, s_snout: float) -> float:
        return self.body.bottom(1.0 - s_snout) - self.offset[1]


def _body_cell(built: Built, j: int) -> Cell:
    body = built.body
    mid = math.sin(body.phi(j) - math.pi / body.segments)
    if mid >= BACK_FROM:
        return built.cell(COLUMN_BACK)
    if mid > BELLY_BELOW:
        return built.cell(COLUMN_FLANK)
    return built.cell(COLUMN_BELLY)


def _uv_body(j: int, s: float, segments: int) -> tuple[float, float]:
    return (j / segments, BODY_UV_V0 + BODY_UV_V_SPAN * s)


def build_body(built: Built) -> None:
    data = built.data
    body = built.body
    m = body.segments
    tail = data.vertex(body.axis(0.0))
    rings = [[data.vertex(body.ring_point(s, j)) for j in range(m)] for s in body.rings]
    snout = data.vertex(body.axis(1.0))
    first = body.rings[0]
    last = body.rings[-1]
    for j in range(m):
        k = (j + 1) % m
        cell = _body_cell(built, j)
        pole_u = (j + 0.5) / m
        corners = (tail, rings[0][k], rings[0][j])
        uv = ((pole_u, BODY_UV_V0), _uv_body(j + 1, first, m), _uv_body(j, first, m))
        out = base._sub(data.centre(corners), body.axis(first + POLE_PROBE))
        data.face(corners, uv, 0, cell, out)
        corners = (snout, rings[-1][j], rings[-1][k])
        uv = (
            (pole_u, BODY_UV_V0 + BODY_UV_V_SPAN),
            _uv_body(j, last, m),
            _uv_body(j + 1, last, m),
        )
        out = base._sub(data.centre(corners), body.axis(last - POLE_PROBE))
        data.face(corners, uv, 0, cell, out)
    for i in range(len(rings) - 1):
        s0 = body.rings[i]
        s1 = body.rings[i + 1]
        for j in range(m):
            k = (j + 1) % m
            corners = (rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j])
            uv = (
                _uv_body(j, s0, m),
                _uv_body(j + 1, s0, m),
                _uv_body(j + 1, s1, m),
                _uv_body(j, s1, m),
            )
            out = base._sub(data.centre(corners), body.axis(0.5 * (s0 + s1)))
            data.face(corners, uv, 0, _body_cell(built, j), out)
    built.tag("body")


def build_eye(built: Built, side: int) -> None:
    """A round bump on the head side (the #21 eye, placed by the species parameters)."""
    data = built.data
    body = built.body
    p = built.params
    s_eye = 1.0 - p["eye_from_snout_sl"]
    angle = p["eye_angle"]
    radius = 0.5 * p["eye_diameter_sl"]
    d = 1e-4
    step = base._sub(body.point(s_eye, angle + d), body.point(s_eye, angle - d))
    phi_per_unit = 2.0 * d / math.sqrt(base._dot(step, step))
    bulge = EYE_BULGE * radius

    def at(rho: float, psi: float, height: float) -> Vec:
        s = s_eye + rho * radius * math.cos(psi)
        phi = angle + rho * radius * math.sin(psi) * phi_per_unit
        q = base._add(body.point(s, phi), base._mul(body.normal(s, phi), height))
        return (q[0] * side, q[1], q[2])

    points: list[Vec] = [at(0.0, 0.0, bulge)]
    local: list[tuple[float, float]] = [(0.0, 0.0)]
    for r, rho in enumerate(EYE_RING_RADII):
        last = r == len(EYE_RING_RADII) - 1
        height = -EYE_RIM_SINK if last else bulge * math.sqrt(1.0 - rho * rho)
        for k in range(EYE_SEGMENTS):
            psi = 2.0 * math.pi * k / EYE_SEGMENTS
            points.append(at(rho, psi, height))
            local.append((rho * math.cos(psi), rho * math.sin(psi)))
    centre_u, centre_v = EYE_UV_CENTRES[0 if side == 1 else 1]
    uvs = [(centre_u + EYE_UV_RADIUS * a, centre_v + EYE_UV_RADIUS * b) for a, b in local]
    indices = [data.vertex(q) for q in points]
    outward = body.normal(s_eye, angle)
    outward = (outward[0] * side, outward[1], outward[2])

    def ring_index(r: int, k: int) -> int:
        return 1 + (r - 1) * EYE_SEGMENTS + (k % EYE_SEGMENTS)

    def add(corner_ids: tuple[int, ...]) -> None:
        corners = tuple(indices[i] for i in corner_ids)
        data.face(corners, tuple(uvs[i] for i in corner_ids), 0, CELL_EYE, outward)

    for k in range(EYE_SEGMENTS):
        add((0, ring_index(1, k), ring_index(1, k + 1)))
    for r in range(1, len(EYE_RING_RADII)):
        for k in range(EYE_SEGMENTS):
            add(
                (
                    ring_index(r, k),
                    ring_index(r, k + 1),
                    ring_index(r + 1, k + 1),
                    ring_index(r + 1, k),
                )
            )
    built.tag("eye_right" if side == 1 else "eye_left")


def _fin_grid(
    built: Built, part: str, grid: list[list[Vec]], normal: Vec, box: str | None = None
) -> None:
    """A fin sheet tagged ``part``; its UV0 island is ``FIN_UV_BOXES[box or part]``."""
    data = built.data
    rows = len(grid)
    columns = len(grid[0])
    u0, v0, u1, v1 = FIN_UV_BOXES[box or part]
    indices = [[data.vertex(q) for q in row] for row in grid]

    def uv(r: int, c: int) -> tuple[float, float]:
        return (u0 + (u1 - u0) * c / (columns - 1), v0 + (v1 - v0) * r / (rows - 1))

    cell = built.cell(COLUMN_FIN)
    for r in range(rows - 1):
        for c in range(columns - 1):
            local = ((r, c), (r, c + 1), (r + 1, c + 1), (r + 1, c))
            corners = tuple(indices[a][b] for a, b in local)
            data.face(corners, tuple(uv(a, b) for a, b in local), 1, cell, normal)
    built.tag(part)


def build_caudal(built: Built) -> None:
    body = built.body
    p = built.params
    s_root = CAUDAL_ROOT_INSET
    centre = body.centre(s_root)
    root_half = 0.4 * (body.top(s_root) - body.bottom(s_root))
    spread = p["caudal_spread_sl"]
    length = p["caudal_length_sl"]
    fork = p["caudal_fork_depth_sl"]
    curve = p["caudal_lobe_curve"]
    rows = int(p["caudal_rows"])
    columns = int(p["caudal_columns"])
    grid: list[list[Vec]] = []
    for r in range(rows + 1):
        u = r / rows
        row: list[Vec] = []
        for c in range(columns + 1):
            v = -1.0 + 2.0 * c / columns
            root = (0.0, centre + v * root_half, s_root - 0.5)
            trail = (0.0, centre + v * spread, -0.5 - length + fork * (1.0 - abs(v) ** curve))
            row.append(base._add(root, base._mul(base._sub(trail, root), u)))
        grid.append(row)
    _fin_grid(built, "caudal", grid, (1.0, 0.0, 0.0))


def build_median(built: Built, fin: str) -> None:
    """Dorsal (above) or anal (below) fin in the centre plane, swept back from its root line."""
    body = built.body
    p = built.params
    upper = fin == "dorsal"
    sign = 1.0 if upper else -1.0
    z_front = 0.5 - p[f"{fin}_front_sl"]
    z_back = 0.5 - p[f"{fin}_back_sl"]

    def outline(z: float) -> float:
        return body.top(z + 0.5) if upper else body.bottom(z + 0.5)

    extreme = body.top_max() if upper else body.bottom_min()
    tip = (0.0, extreme + sign * p[f"{fin}_reach_sl"], z_front - p[f"{fin}_tip_back_sl"])
    rear = (
        0.0,
        outline(z_back) + sign * p[f"{fin}_rear_height_sl"],
        z_back - p[f"{fin}_rear_back_sl"],
    )
    height = abs(tip[1] - outline(z_front))
    sag = p[f"{fin}_edge_sag"]
    rows = int(p[f"{fin}_rows"])
    columns = int(p[f"{fin}_columns"])
    grid: list[list[Vec]] = []
    for r in range(rows + 1):
        lift = r / rows
        row: list[Vec] = []
        for c in range(columns + 1):
            t = c / columns
            z = z_front + t * (z_back - z_front)
            root = (0.0, outline(z) - sign * FIN_ROOT_SINK, z)
            edge = base._add(tip, base._mul(base._sub(rear, tip), t))
            edge = (0.0, edge[1] - sign * sag * height * math.sin(math.pi * t), edge[2])
            row.append(base._add(root, base._mul(base._sub(edge, root), lift)))
        grid.append(row)
    _fin_grid(built, fin, grid, (1.0, 0.0, 0.0))


def build_adipose(built: Built) -> None:
    """Small fleshy fin on the back before the tail (tetras and catfish); none at height 0."""
    p = built.params
    height = p["adipose_height_sl"]
    if height <= 0.0:
        return
    body = built.body
    z_front = 0.5 - p["adipose_front_sl"]
    z_back = 0.5 - p["adipose_back_sl"]
    tip = (0.0, body.top(z_back + 0.5) + height, z_back - 0.3 * (z_front - z_back))
    rear = (0.0, body.top(z_back + 0.5) + 0.25 * height, z_back - 0.45 * (z_front - z_back))
    rows = 2
    columns = 3
    grid: list[list[Vec]] = []
    for r in range(rows + 1):
        lift = r / rows
        row: list[Vec] = []
        for c in range(columns + 1):
            t = c / columns
            z = z_front + t * (z_back - z_front)
            root = (0.0, body.top(z + 0.5) - FIN_ROOT_SINK, z)
            front_edge = (
                0.0,
                body.top(z_front + 0.5) + 0.2 * height,
                z_front - 0.2 * (z_front - z_back),
            )
            edge = rear
            if t < 1.0:
                edge = base._add(front_edge, base._mul(base._sub(tip, front_edge), t))
            row.append(base._add(root, base._mul(base._sub(edge, root), lift)))
        grid.append(row)
    _fin_grid(built, "adipose", grid, (1.0, 0.0, 0.0))


def build_pectorals(built: Built) -> None:
    body = built.body
    p = built.params
    length = p["pectoral_length_sl"]
    angle = p["pectoral_angle"]
    s = 1.0 - p["head_length_sl"] - p["pectoral_behind_head_sl"]
    normal = body.normal(s, angle)
    root = base._sub(body.point(s, angle), base._mul(normal, PECTORAL_ROOT_SINK))
    direction = base._norm((p["pectoral_spread"], p["pectoral_droop"], -1.0))
    up = (0.0, 1.0, 0.0)
    across = base._norm(base._sub(up, base._mul(direction, base._dot(direction, up))))
    rows = len(PECTORAL_HALF_WIDTH)
    grid: list[list[Vec]] = []
    for r in range(rows):
        u = r / (rows - 1)
        row: list[Vec] = []
        for v in (-1.0, 0.0, 1.0):
            reach = length * u * (1.0 - 0.1 * u**4 * abs(v))
            offset = v * PECTORAL_HALF_WIDTH[r] * length * p["pectoral_width"]
            along = base._add(root, base._mul(direction, reach))
            row.append(base._add(along, base._mul(across, offset)))
        grid.append(row)
    facing = base._cross(across, direction)
    if base._dot(facing, (1.0, 0.0, 0.0)) < 0.0:
        facing = base._mul(facing, -1.0)
    _fin_grid(built, "pectoral_right", grid, facing)
    left = [[(-q[0], q[1], q[2]) for q in row] for row in grid]
    _fin_grid(built, "pectoral_left", left, (-facing[0], facing[1], facing[2]))


def _ribbon(
    root: Vec,
    direction: Vec,
    across: Vec,
    length: float,
    root_width: float,
    tip_width: float,
    curl: float,
    rows: int,
) -> list[list[Vec]]:
    """A tapered strip: rows along ``direction``, three vertices across, a backward curl."""
    grid: list[list[Vec]] = []
    for r in range(rows + 1):
        u = r / rows
        half = 0.5 * (root_width + (tip_width - root_width) * u)
        along = base._add(root, base._mul(direction, length * u))
        centre = base._add(along, (0.0, 0.0, -curl * u * u))
        grid.append([base._add(centre, base._mul(across, v * half)) for v in (-1.0, 0.0, 1.0)])
    return grid


def build_pelvics(built: Built) -> None:
    body = built.body
    p = built.params
    s = 1.0 - p["pelvic_from_snout_sl"]
    x = p["pelvic_x_sl"]
    root = (x, body.bottom(s) + PELVIC_ROOT_SINK, s - 0.5)
    down = math.radians(p["pelvic_down_deg"])
    out = math.radians(p["pelvic_out_deg"])
    direction = base._norm(
        (math.sin(out), -math.sin(down) * math.cos(out), -math.cos(down) * math.cos(out))
    )
    across = base._norm(base._cross((1.0, 0.0, 0.0), direction))
    grid = _ribbon(
        root,
        direction,
        across,
        p["pelvic_length_sl"],
        p["pelvic_root_width_sl"],
        p["pelvic_tip_width_sl"],
        p["pelvic_curl_sl"],
        int(p["pelvic_rows"]),
    )
    facing = base._norm(base._cross(across, direction))
    if base._dot(facing, (1.0, 0.0, 0.0)) < 0.0:
        facing = base._mul(facing, -1.0)
    _fin_grid(built, "pelvic_right", grid, facing)
    left = [[(-q[0], q[1], q[2]) for q in row] for row in grid]
    _fin_grid(built, "pelvic_left", left, (-facing[0], facing[1], facing[2]))


def build_barbels(built: Built) -> None:
    """Two pairs of thin strips under the snout, pointing down, out and slightly forward."""
    p = built.params
    pairs = int(p["barbel_pairs"])
    body = built.body
    s = 1.0 - p["barbel_from_snout_sl"]
    down = math.radians(p["barbel_down_deg"])
    for pair in range(pairs):
        x = p["barbel_x_sl"][pair]
        out = math.radians(p["barbel_out_deg"]) * (1.0 + 0.5 * pair)
        horizontal = math.cos(down)
        direction = base._norm(
            (horizontal * math.sin(out), -math.sin(down), horizontal * math.cos(out))
        )
        across = base._norm(base._cross(direction, (0.0, 1.0, 0.0)))
        root = (x, body.bottom(s) + BARBEL_ROOT_SINK, s - 0.5)
        width = p["barbel_root_width_sl"]
        grid = _ribbon(
            root, direction, across, p["barbel_length_sl"], width, 0.3 * width, 0.0, BARBEL_ROWS
        )
        facing = base._norm(base._cross(across, direction))
        if base._dot(facing, (1.0, 0.0, 0.0)) < 0.0:
            facing = base._mul(facing, -1.0)
        _fin_grid(built, f"barbel_{2 * pair}", grid, facing)
        left = [[(-q[0], q[1], q[2]) for q in row] for row in grid]
        _fin_grid(built, f"barbel_{2 * pair + 1}", left, (-facing[0], facing[1], facing[2]))


def build_species(params: dict) -> Built:
    """Build a species from its flat parameters; the kinds pick the body class and fin builders."""
    import fish_kinds  # noqa: PLC0415 (fish_kinds imports this module)

    bodies: dict[str, Callable[[dict], SpeciesBody]] = {
        "loft": SpeciesBody,
        **fish_kinds.BODY_CLASSES,
    }
    caudals: dict[str, Callable[[Built], None]] = {
        "forked": build_caudal,
        **fish_kinds.CAUDAL_BUILDERS,
    }
    medians: dict[str, Callable[[Built, str], None]] = {
        "swept": build_median,
        **fish_kinds.MEDIAN_BUILDERS,
    }
    built = Built(bodies[params["body_kind"]](params), params)
    build_body(built)
    build_eye(built, 1)
    build_eye(built, -1)
    data = built.data
    body_vertex_count = len(data.vertices)
    caudals[params["caudal_kind"]](built)
    medians[params["median_kind"]](built, "dorsal")
    medians[params["median_kind"]](built, "anal")
    build_adipose(built)
    build_pectorals(built)
    build_pelvics(built)
    build_barbels(built)
    body = data.vertices[:body_vertex_count]
    low = [min(q[i] for q in body) for i in range(3)]
    high = [max(q[i] for q in body) for i in range(3)]
    if abs((high[2] - low[2]) - 1.0) > 1e-9:
        raise GeneratorError(f"internal: body length is {high[2] - low[2]}, must be 1.0")
    built.offset = (0.5 * (low[0] + high[0]), 0.5 * (low[1] + high[1]), 0.5 * (low[2] + high[2]))
    data.vertices = [base._sub(q, built.offset) for q in data.vertices]
    return built


# --- palette atlas and PNG writing ---


def png_bytes(width: int, height: int, channels: int, pixel: Callable[[int, int], bytes]) -> bytes:
    """8-bit RGB (3) or RGBA (4) PNG, row 0 at the top; deterministic (zlib level 9)."""
    colour_type = {3: 2, 4: 6}[channels]
    rows = [b"\x00" + b"".join(pixel(x, y) for x in range(width)) for y in range(height)]

    def chunk(tag: bytes, payload: bytes) -> bytes:
        crc = zlib.crc32(tag + payload) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", crc)

    header = struct.pack(">IIBBBBB", width, height, 8, colour_type, 0, 0, 0)
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", header)
        + chunk(b"IDAT", zlib.compress(b"".join(rows), 9))
        + chunk(b"IEND", b"")
    )


def atlas_png() -> bytes:
    """The shared atlas of ADR 0013 rule 13: the #34 grid with the slot sub-grid in cell (1, 3)."""
    size = base.ATLAS_GRID * base.ATLAS_CELL_PX
    slot_x, slot_y = SLOT_ORIGIN

    def pixel(x: int, y: int) -> bytes:
        rgb = FISH_ATLAS_PALETTE[y // base.ATLAS_CELL_PX][x // base.ATLAS_CELL_PX]
        if slot_x <= x < slot_x + base.ATLAS_CELL_PX and slot_y <= y < size:
            sub_column = (x - slot_x) // SUB_PX
            slot = 2 * ((y - slot_y) // SUB_PX) + sub_column // 4
            rgb = SLOT_PALETTE[slot][sub_column % 4]
        return bytes(((rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF))

    return png_bytes(size, size, 3, pixel)


# --- mask painting ---

SUBSAMPLES = ((0.25, 0.25), (0.75, 0.25), (0.25, 0.75), (0.75, 0.75))


def _region_function(built: Built) -> Callable[[str, Vec], tuple[float, float]]:
    """(R, G) coverage of a surface point, by the species pattern."""
    pattern = built.params["pattern"]
    kind = pattern["kind"]

    def local(point: Vec) -> tuple[float, float, float]:
        s = 0.5 - point[2]
        bottom = built.frame_bottom(min(max(s, 0.0), 1.0))
        top = built.frame_top(min(max(s, 0.0), 1.0))
        depth = max(top - bottom, 1e-6)
        return s, bottom, depth

    if kind == "neon_stripe":

        def neon(part: str, point: Vec) -> tuple[float, float]:
            if part != "body":
                return 0.0, 0.0
            s, bottom, depth = local(point)
            share = (point[1] - bottom) / depth
            red = 0.0
            if share <= pattern["red_top_share"] and s >= pattern["red_from_sl"] + pattern[
                "red_slant_sl"
            ] * (share / pattern["red_top_share"]):
                red = 1.0
            stripe = 0.0
            if pattern["stripe_from_sl"] <= s <= pattern["stripe_to_sl"]:
                lower = bottom + pattern["red_top_share"] * depth
                upper = min(
                    lower + pattern["stripe_width_sl"],
                    bottom + depth * (1.0 - pattern["stripe_back_margin"]),
                )
                if lower <= point[1] <= upper:
                    stripe = 1.0
            return stripe, red

        return neon

    if kind == "vertical_bars":

        def bars(part: str, point: Vec) -> tuple[float, float]:
            if part != "body" and not (pattern["bars_on_fins"] and part in ("dorsal", "anal")):
                return 0.0, 0.0
            s = 0.5 - point[2]
            half = 0.5 * pattern["bar_width_sl"]
            for centre in pattern["bar_centres_sl"]:
                if abs(s - (centre - pattern["bar_slant"] * point[1])) <= half:
                    return 1.0, 0.0
            return 0.0, 0.0

        return bars

    def patch(part: str, point: Vec) -> tuple[float, float]:
        if part != "body":
            return 0.0, 0.0
        s, bottom, depth = local(point)
        share = (point[1] - bottom) / depth
        flank = 0.0
        start = pattern["patch_from_sl"]
        end = pattern["patch_to_sl"]
        if start <= s <= end:
            envelope = math.sin(math.pi * (s - start) / (end - start)) ** 0.5
            if abs(share - pattern["patch_centre_share"]) <= pattern["patch_half_share"] * envelope:
                flank = 1.0
        head = 0.0
        ds = (s - pattern["head_patch_centre_sl"]) / pattern["head_patch_radius_sl"]
        dh = (share - pattern["head_patch_share"]) / pattern["head_patch_half_share"]
        if ds * ds + dh * dh <= 1.0:
            head = 1.0
        return flank, head

    return patch


def _paint_triangles(
    built: Built, region: Callable[[str, Vec], tuple[float, float]]
) -> tuple[list[list[float]], list[int], list[str]]:
    """Rasterise every body and fin triangle in UV0 space; (R, G) sums, counts and texel kinds."""
    size = MASK_SIZE
    sums = [[0.0, 0.0] for _ in range(size * size)]
    counts = [0] * (size * size)
    kinds = [""] * (size * size)
    data = built.data
    for face, uvs, part in zip(data.faces, data.uv0, built.parts, strict=True):
        if part.startswith("eye"):
            continue
        kind = "body" if part == "body" else "fin"
        for k in range(1, len(face) - 1):
            ids = (0, k, k + 1)
            corners = [(uvs[i][0] * size, (1.0 - uvs[i][1]) * size) for i in ids]
            points = [data.vertices[face[i]] for i in ids]
            (ax, ay), (bx, by), (cx, cy) = corners
            det = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
            if abs(det) < 1e-12:
                continue
            x0 = max(0, math.floor(min(ax, bx, cx)) - 1)
            x1 = min(size - 1, math.ceil(max(ax, bx, cx)) + 1)
            y0 = max(0, math.floor(min(ay, by, cy)) - 1)
            y1 = min(size - 1, math.ceil(max(ay, by, cy)) + 1)
            for ty in range(y0, y1 + 1):
                for tx in range(x0, x1 + 1):
                    index = ty * size + tx
                    for sx, sy in SUBSAMPLES:
                        qx = tx + sx
                        qy = ty + sy
                        l0 = ((by - cy) * (qx - cx) + (cx - bx) * (qy - cy)) / det
                        l1 = ((cy - ay) * (qx - cx) + (ax - cx) * (qy - cy)) / det
                        l2 = 1.0 - l0 - l1
                        if l0 < -1e-9 or l1 < -1e-9 or l2 < -1e-9:
                            continue
                        q = base._add(
                            base._add(base._mul(points[0], l0), base._mul(points[1], l1)),
                            base._mul(points[2], l2),
                        )
                        r, g = region(part, q)
                        sums[index][0] += r
                        sums[index][1] += g
                        counts[index] += 1
                        kinds[index] = kind
    return sums, counts, kinds


def _dilate(values: list[list[float]], kinds: list[str], passes: int) -> None:
    """Grow painted texels by ``passes`` texels into unpainted ones (8-neighbourhood)."""
    size = MASK_SIZE
    for _ in range(passes):
        grown: list[tuple[int, list[float], str]] = []
        for y in range(size):
            for x in range(size):
                index = y * size + x
                if kinds[index]:
                    continue
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        nx = x + dx
                        ny = y + dy
                        if 0 <= nx < size and 0 <= ny < size and kinds[ny * size + nx]:
                            neighbour = ny * size + nx
                            grown.append((index, list(values[neighbour]), kinds[neighbour]))
                            break
                    else:
                        continue
                    break
        for index, value, kind in grown:
            values[index] = value
            kinds[index] = kind


def _eye_band(built: Built, gu: float, gv: float) -> int | None:
    """Band 0..3 of a texel centre in Godot UV inside an eye island; None outside both islands."""
    p = built.params
    pupil = p["eye_pupil_of_eye"] if p["eye_iris_ring"] else EYE_ISLAND_MARGIN
    dot_angle = math.radians(p["eye_dot_angle_deg"])
    dot = (p["eye_dot_offset"] * math.cos(dot_angle), p["eye_dot_offset"] * math.sin(dot_angle))
    for centre_u, centre_v in EYE_UV_CENTRES:
        a = (gu - centre_u) / EYE_UV_RADIUS
        b = ((1.0 - gv) - centre_v) / EYE_UV_RADIUS
        rho = math.hypot(a, b)
        if rho > EYE_ISLAND_MARGIN:
            continue
        if math.hypot(a - dot[0], b - dot[1]) <= p["eye_dot_of_eye"]:
            return 3
        return 1 if rho <= pupil else 2
    return None


def _region_for(built: Built) -> Callable[[str, Vec], tuple[float, float]]:
    """The #179 pattern kinds come from fish_kinds; the #34 kinds keep ``_region_function``.

    A ``fan`` or ``flowing`` caudal fin adds its tail pattern on top (``fish_kinds``); the
    ``forked`` caudal of the #34 species adds nothing, so their masks keep their bytes.
    """
    import fish_kinds  # noqa: PLC0415 (fish_kinds imports this module)

    new_kind = fish_kinds.REGION_FUNCTIONS.get(built.params["pattern"]["kind"])
    region = new_kind(built) if new_kind else _region_function(built)
    return fish_kinds.with_tail_pattern(built, region)


def mask_png(built: Built) -> bytes:
    region = _region_for(built)
    sums, counts, kinds = _paint_triangles(built, region)
    size = MASK_SIZE
    values = [
        [sums[i][0] / counts[i], sums[i][1] / counts[i]] if counts[i] else [0.0, 0.0]
        for i in range(size * size)
    ]
    _dilate(values, kinds, 2)
    exclude_r = built.params["tint_excludes_pattern_r"]
    # D3 of #180: only the nose_tail_bars kind holds this key, so earlier masks keep their bytes
    exclude_g = bool(built.params["pattern"].get("tint_excludes_pattern_g", False))
    texels: list[bytes] = []
    for y in range(size):
        for x in range(size):
            index = y * size + x
            band = _eye_band(built, (x + 0.5) / size, (y + 0.5) / size)
            if band is not None:
                texels.append(bytes((0, 0, 85 * band, 0)))
                continue
            red = round(255 * min(max(values[index][0], 0.0), 1.0))
            green = round(255 * min(max(values[index][1], 0.0), 1.0))
            alpha = 0
            if (
                kinds[index] == "body"
                and not (exclude_r and red >= 128)
                and not (exclude_g and green >= 128)
            ):
                alpha = 255
            texels.append(bytes((red, green, 0, alpha)))
    return png_bytes(size, size, 4, lambda x, y: texels[y * size + x])


def triangle_count(built: Built) -> int:
    return sum(len(face) - 2 for face in built.data.faces)
