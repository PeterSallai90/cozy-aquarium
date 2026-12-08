"""Geometry and pattern kinds of #179 for the species mode of generate_fish.py.

Pure Python (no bpy). ``fish_species.build_species`` and ``fish_species.mask_png`` reach these by
dispatch on the ``kind`` of a parameter group; the #34 kinds (``loft`` body, ``forked`` caudal,
``swept`` median fins, ``neon_stripe``, ``vertical_bars`` and ``flank_patch`` patterns) stay in
``fish_species.py`` with their numeric path unchanged. The keys and ranges of every kind are in
``fish_species.KIND_SCHEMAS``.

- ``disc`` body (discus): a deep, round, laterally flat body whose side outline is a
  superellipse around its deepest point, behind a short straight peduncle.
- ``eel`` body (kuhli loach): a long, slender, nearly round body, a plateau with a tapered head
  and tail, with evenly spaced rings (``ring_end_density`` blends towards cosine spacing).
- ``fan`` caudal (guppy, discus, kuhli loach): a broad delta or fan tail from a narrow root to a
  wide trailing edge, down to a short rounded fin or fin fold, with an optional tail pattern in
  mask R (``caudal_pattern_share``, ``with_tail_pattern``).
- ``flowing`` caudal (betta): the fan plus a downward sag, soft lateral folds and a wavy edge.
- ``flowing`` median fins (betta, guppy, discus): long dorsal and anal fins whose free edge is a
  curve from a raked front tip to a trailing tip that may stream behind the base, or (``follow``)
  a low fringe along a round body outline.
- ``bands`` pattern (kuhli loach): evenly spaced dark saddles (mask R) over the back and down the
  flanks, plus an optional dark head cap.
- ``lateral_stripes`` pattern (#180: zebra danio, cherry barb): dark stripes (mask R) that run
  along the body, each at a share of the local body depth, optionally continued onto a forked
  caudal fin.

Every body kind uses the #34 body UV layout (``u = j / segments`` around the ring,
``v = 0.02 + 0.6 * s`` along the body) through ``fish_species.build_body``. Fins are separate
sheets that share no vertex with another part. A fan or flowing caudal fin uses the wide
``caudal_wide`` UV island beside flowing median fins and the #34 ``caudal`` island beside swept
ones, so islands never overlap.
"""

from __future__ import annotations

import math
from collections.abc import Callable

import fish_species as fs
import generate_fish as base

Vec = tuple[float, float, float]
MIDPLANE_NORMAL: Vec = (1.0, 0.0, 0.0)


def _init_common(body: fs.SpeciesBody, p: dict) -> None:
    """The fields that ``SpeciesBody`` methods read, set from the shared body keys."""
    depth = p["body_depth_sl"]
    body.top_height = depth * p["dorsal_share"]
    body.belly_height = depth - body.top_height
    body.half_width_max = 0.5 * p["body_width_sl"]
    body.side_level = p["side_level"]
    body.exponent_top = 2.0 / p["section_exponent_top"]
    body.exponent_belly = 2.0 / p["section_exponent_belly"]
    body.nose_cap = p["nose_cap_sl"]
    body.tail_cap = p["tail_cap_sl"]
    body.segments = int(p["body_ring_segments"])


def _cosine_rings(count: int) -> list[float]:
    return [0.5 * (1.0 - math.cos(math.pi * i / (count + 1))) for i in range(1, count + 1)]


class DiscBody(fs.SpeciesBody):
    """Disc body: the back, belly and width outlines are superellipses around ``disc_peak_at``.

    Behind ``peduncle_length_sl`` (from the tail base) the outline is the flat peduncle; from there
    to the snout the outline rises as ``(1 - |t| ** n) ** (1 / n)`` with ``t`` running from -1 at
    the peduncle through 0 at the deepest point to 1 at the snout, on top of the peduncle share
    behind the peak and the snout share in front of it. The #34 caps close both poles.
    """

    def __init__(self, p: dict) -> None:  # noqa: D107 (the loft fields come from _init_common)
        _init_common(self, p)
        self.peak = p["disc_peak_at"]
        self.start = p["peduncle_length_sl"]
        self.disc_outlines = {
            "top": (p["peduncle_share"], p["snout_share"], p["disc_roundness"]),
            "belly": (p["peduncle_share"], p["snout_share"], p["disc_roundness"]),
            "width": (p["width_peduncle"], p["width_snout"], p["width_roundness"]),
        }
        self.rings = _cosine_rings(int(p["body_ring_count"]))

    def _profile(self, name: str, s: float) -> float:
        rear, front, exponent = self.disc_outlines[name]
        if s <= self.start:
            return rear
        x = (s - self.start) / (1.0 - self.start)
        if x < self.peak:
            t = (self.peak - x) / self.peak
            floor = rear
        else:
            t = (x - self.peak) / (1.0 - self.peak)
            floor = front
        shape = max(0.0, 1.0 - min(t, 1.0) ** exponent) ** (1.0 / exponent)
        return floor + (1.0 - floor) * shape


class EelBody(fs.SpeciesBody):
    """Eel body: full depth between a smooth tail taper and a power-curve head taper."""

    def __init__(self, p: dict) -> None:  # noqa: D107 (the loft fields come from _init_common)
        _init_common(self, p)
        self.head_taper = p["head_taper_sl"]
        self.tail_taper = p["tail_taper_sl"]
        self.snout_curve = p["snout_curve"]
        self.eel_outlines = {
            "top": (p["peduncle_share"], p["snout_share"]),
            "belly": (p["peduncle_share"], p["snout_share"]),
            "width": (p["width_peduncle"], p["width_snout"]),
        }
        count = int(p["body_ring_count"])
        density = p["ring_end_density"]
        even = [i / (count + 1) for i in range(1, count + 1)]
        cosine = _cosine_rings(count)
        self.rings = [(1.0 - density) * e + density * c for e, c in zip(even, cosine, strict=True)]

    def _profile(self, name: str, s: float) -> float:
        rear, front = self.eel_outlines[name]
        head_start = 1.0 - self.head_taper
        if s > head_start:
            t = (s - head_start) / self.head_taper
            return 1.0 - (1.0 - front) * t**self.snout_curve
        if s < self.tail_taper:
            return rear + (1.0 - rear) * base._smoothstep(s / self.tail_taper)
        return 1.0


def _fan_caudal(built: fs.Built, flowing: bool) -> None:
    """Fan (and flowing) caudal fin: rows from the root line to the trailing edge."""
    body = built.body
    p = built.params
    s_root = fs.CAUDAL_ROOT_INSET
    centre = body.centre(s_root)
    root_half = p["caudal_root_share"] * (body.top(s_root) - body.bottom(s_root))
    length = p["caudal_length_sl"]
    spread = p["caudal_spread_sl"]
    flare = p["caudal_flare"]
    pull = p["caudal_corner_pull"]
    curve = p["caudal_edge_curve"]
    tilt = p["caudal_tilt_sl"]
    rows = int(p["caudal_rows"])
    columns = int(p["caudal_columns"])
    z_root = s_root - 0.5
    grid: list[list[Vec]] = []
    for r in range(rows + 1):
        u = r / rows
        row: list[Vec] = []
        for c in range(columns + 1):
            v = -1.0 + 2.0 * c / columns
            root_y = centre + v * root_half
            trail_y = centre + tilt + v * spread
            trail_z = -0.5 - length * (1.0 - pull * abs(v) ** curve)
            x = 0.0
            if flowing:
                lobes = abs(math.sin(0.5 * math.pi * p["caudal_scallops"] * (v + 1.0)))
                trail_z += p["caudal_scallop_sl"] * lobes
                x = p["caudal_fold_sl"] * math.sin(math.pi * p["caudal_folds"] * v) * u**1.5
            y = root_y + (trail_y - root_y) * u**flare
            if flowing:
                y -= p["caudal_droop_sl"] * u * u
            row.append((x, y, z_root + (trail_z - z_root) * u))
        grid.append(row)
    box = "caudal" if p["median_kind"] == "swept" else "caudal_wide"
    fs._fin_grid(built, "caudal", grid, MIDPLANE_NORMAL, box)


def build_fan_caudal(built: fs.Built) -> None:
    _fan_caudal(built, flowing=False)


def build_flowing_caudal(built: fs.Built) -> None:
    _fan_caudal(built, flowing=True)


def build_flowing_median(built: fs.Built, fin: str) -> None:
    """Dorsal (above) or anal (below) fin: root on the body outline, free edge a quadratic curve.

    The free edge runs from the front tip (``reach_sl`` beyond the outline at the front end of the
    base, leaning back by ``rake_sl``) to the trailing tip (``rear_reach_sl`` beyond the outline at
    the back end of the base, ``trail_sl`` behind it); ``fullness`` bulges it outward. ``follow``
    adds the rise of the body outline over the straight line between the two base ends (at the
    ``z`` of the edge point), so at 1 the edge runs at the reach heights along a round outline
    (the discus fringe); at 0 it adds exactly 0.0 and the edge is the plain curve.
    """
    body = built.body
    p = built.params
    upper = fin == "dorsal"
    sign = 1.0 if upper else -1.0
    z_front = 0.5 - p[f"{fin}_front_sl"]
    z_back = 0.5 - p[f"{fin}_back_sl"]

    def outline(z: float) -> float:
        s = min(max(z + 0.5, 0.0), 1.0)
        return body.top(s) if upper else body.bottom(s)

    reach = p[f"{fin}_reach_sl"]
    rear_reach = p[f"{fin}_rear_reach_sl"]
    tip = (outline(z_front) + sign * reach, z_front - p[f"{fin}_rake_sl"])
    trail = (outline(z_back) + sign * rear_reach, z_back - p[f"{fin}_trail_sl"])
    bulge = sign * p[f"{fin}_fullness"] * max(reach, rear_reach)
    control = (0.5 * (tip[0] + trail[0]) + bulge, 0.5 * (tip[1] + trail[1]))
    follow = p[f"{fin}_follow"]
    base_front = outline(z_front)
    base_back = outline(z_back)
    fold = p[f"{fin}_fold_sl"]
    folds = int(p[f"{fin}_folds"])
    rows = int(p[f"{fin}_rows"])
    columns = int(p[f"{fin}_columns"])
    grid: list[list[Vec]] = []
    for r in range(rows + 1):
        lift = r / rows
        row: list[Vec] = []
        for c in range(columns + 1):
            t = c / columns
            z = z_front + t * (z_back - z_front)
            root = (outline(z) - sign * fs.FIN_ROOT_SINK, z)
            a, b, d = (1.0 - t) ** 2, 2.0 * t * (1.0 - t), t * t
            edge = (
                a * tip[0] + b * control[0] + d * trail[0],
                a * tip[1] + b * control[1] + d * trail[1],
            )
            if follow > 0.0:
                chord = base_front + t * (base_back - base_front)
                edge = (edge[0] + follow * (outline(edge[1]) - chord), edge[1])
            x = fold * math.sin(2.0 * math.pi * folds * t) * lift**1.5
            row.append(
                (
                    x,
                    root[0] + (edge[0] - root[0]) * lift,
                    root[1] + (edge[1] - root[1]) * lift,
                )
            )
        grid.append(row)
    fs._fin_grid(built, fin, grid, MIDPLANE_NORMAL, f"{fin}_flowing")


def bands_region(built: fs.Built) -> Callable[[str, Vec], tuple[float, float]]:
    """(R, G) of the ``bands`` pattern: dark saddles in R, G unused."""
    pattern = built.params["pattern"]
    count = int(pattern["band_count"])
    start = pattern["band_from_sl"]
    spacing = (pattern["band_to_sl"] - start) / count
    half = 0.5 * pattern["band_width_share"] * spacing
    lowest_share = 1.0 - pattern["band_down_share"]
    slant = pattern["band_slant"]
    head_cap = pattern["head_cap_sl"]
    on_fins = pattern["bands_on_fins"]

    def bands(part: str, point: Vec) -> tuple[float, float]:
        if part != "body" and not (on_fins and part in ("dorsal", "anal")):
            return 0.0, 0.0
        s = 0.5 - point[2]
        if part == "body":
            clamped = min(max(s, 0.0), 1.0)
            bottom = built.frame_bottom(clamped)
            depth = max(built.frame_top(clamped) - bottom, 1e-6)
            if (point[1] - bottom) / depth < lowest_share:
                return 0.0, 0.0
            if s <= head_cap:
                return 1.0, 0.0
        shifted = s - slant * point[1]
        index = math.floor((shifted - start) / spacing)
        if 0 <= index < count and abs(shifted - (start + (index + 0.5) * spacing)) <= half:
            return 1.0, 0.0
        return 0.0, 0.0

    return bands


def lateral_stripes_region(built: fs.Built) -> Callable[[str, Vec], tuple[float, float]]:
    """(R, G) of the ``lateral_stripes`` pattern: dark stripes along the body in R, G unused.

    The set spans ``stripe_bottom_share`` .. ``stripe_top_share`` of the local body depth (the
    frame of the neon stripe: ``frame_bottom`` and ``frame_top``), split into ``stripe_count``
    equal spacings with one stripe of ``stripe_width_share`` of the spacing centred in each, from
    ``stripe_from_sl`` to ``stripe_to_sl`` (from the snout). So a stripe follows the outline and
    narrows with the body towards the peduncle. With ``stripes_on_caudal`` the same shares run on
    a forked caudal fin, measured across the local fin height (root line to the lobe tips), so the
    stripes continue along the fin rays into both lobes.
    """
    pattern = built.params["pattern"]
    count = int(pattern["stripe_count"])
    start = pattern["stripe_from_sl"]
    end = pattern["stripe_to_sl"]
    low = pattern["stripe_bottom_share"]
    spacing = (pattern["stripe_top_share"] - low) / count
    half = 0.5 * pattern["stripe_width_share"] * spacing
    on_caudal = pattern["stripes_on_caudal"]
    p = built.params
    body = built.body
    s_root = fs.CAUDAL_ROOT_INSET
    # the forked caudal of fs.build_caudal: root half-height 0.4 of the root depth, lobe tips at
    # caudal_spread_sl, the tips caudal_length_sl behind the tail base (pre-offset frame)
    root_centre = body.centre(s_root) - built.offset[1]
    root_half = 0.4 * (body.top(s_root) - body.bottom(s_root))
    z_root = s_root - 0.5 - built.offset[2]
    z_tip = -0.5 - p["caudal_length_sl"] - built.offset[2]

    def in_stripe(share: float) -> bool:
        index = math.floor((share - low) / spacing)
        return 0 <= index < count and abs(share - (low + (index + 0.5) * spacing)) <= half

    def stripes(part: str, point: Vec) -> tuple[float, float]:
        if part == "body":
            s = 0.5 - point[2]
            if not start <= s <= end:
                return 0.0, 0.0
            clamped = min(max(s, 0.0), 1.0)
            bottom = built.frame_bottom(clamped)
            depth = max(built.frame_top(clamped) - bottom, 1e-6)
            return (1.0 if in_stripe((point[1] - bottom) / depth) else 0.0), 0.0
        if part == "caudal" and on_caudal:
            along = min(max((z_root - point[2]) / (z_root - z_tip), 0.0), 1.0)
            fin_half = root_half + (p["caudal_spread_sl"] - root_half) * along
            share = 0.5 + 0.5 * (point[1] - root_centre) / max(fin_half, 1e-6)
            return (1.0 if in_stripe(share) else 0.0), 0.0
        return 0.0, 0.0

    return stripes


def with_tail_pattern(
    built: fs.Built, region: Callable[[str, Vec], tuple[float, float]]
) -> Callable[[str, Vec], tuple[float, float]]:
    """``region`` plus mask R on the rear ``caudal_pattern_share`` of a fan or flowing tail.

    The share is measured along the body axis from the root line of the fin (``z`` of the root
    minus ``z`` of the point, against ``caudal_length_sl``), so the coloured field of a guppy tail
    starts at a straight line across the fin. Other caudal kinds, and a share of 0, return
    ``region`` itself.
    """
    p = built.params
    if p["caudal_kind"] not in CAUDAL_BUILDERS or p["caudal_pattern_share"] <= 0.0:
        return region
    z_root = fs.CAUDAL_ROOT_INSET - 0.5
    start = (1.0 - p["caudal_pattern_share"]) * p["caudal_length_sl"]

    def tail(part: str, point: Vec) -> tuple[float, float]:
        red, green = region(part, point)
        if part == "caudal" and z_root - point[2] >= start:
            red = 1.0
        return red, green

    return tail


BODY_CLASSES: dict[str, Callable[[dict], fs.SpeciesBody]] = {"disc": DiscBody, "eel": EelBody}
CAUDAL_BUILDERS: dict[str, Callable[[fs.Built], None]] = {
    "fan": build_fan_caudal,
    "flowing": build_flowing_caudal,
}
MEDIAN_BUILDERS: dict[str, Callable[[fs.Built, str], None]] = {"flowing": build_flowing_median}
REGION_FUNCTIONS: dict[str, Callable[[fs.Built], Callable[[str, Vec], tuple[float, float]]]] = {
    "bands": bands_region,
    "lateral_stripes": lateral_stripes_region,
}
