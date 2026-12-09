# ADR 0016: Fish and placed items: obstacle input, avoidance and the item-aware recovery target

- Status: Accepted (pull request for #168; gated by `needs:owner`)
- Date: 2026-11-29
- Decision log reference: none (no row D1 to D21 changes; D16, D18 and D20 are the guards).
  Extends ADR 0015 rules 4, 6, 7 and 8; changes none of them.
- Issue: #168 (B24b item avoidance and stuck rule); used by #162 (stacking and leaning items),
  #37 (feeding), #49 (performance) and a later cave or hiding-place feature

## Context

ADR 0015 made the fish swim in a pure steering model (`FishSwimSim`) that knows the glass, the
bed, the band and other fish, and named #168 as the issue that adds placed items: "#168 adds item
obstacles to `FishSwimLimits` and the stuck rule, and reuses `begin_recovery`". The BA decisions
on #168 fix the behaviour: an item is a 3D box (the #33 footprint rectangle, `footprint_cm` x and z
times `scale`, rotated by `rotation_y`, from the bed up to `footprint_cm.y` times `scale`); a fish
is its centre point plus an avoidance radius (0.25 x adult length horizontally, 0.18 for the
angelfish, 0.3 or 0.5 x length vertically); "inside" is the centre in the box; an item placed over a
fish uses the one recovery ease of #35; the recovery target must not cross a second item, and in the
sealed case the fish takes the path that crosses the fewest items for at most 2 s (owner decision,
"Pass through, max 2 s"). This ADR decides how items reach the model and how the one target search
and the stuck rule learn about them, because #162 and a later cave feature build on the same input.

## Decision

1. **Plain obstacle input in the world.** `FishSwimObstacle` (`game/systems/fish/`, RefCounted)
   is one item as plain numbers: the item uid, the plan-view centre (x, z), the half size of the
   footprint, the yaw angle and the top height (metres, tank frame). The box reaches from the bed
   up to the top. `FishSwimObstacles` holds the set of one tank (never null; empty by default)
   with the queries the model needs (contains a point, closest point and outward normal of a
   footprint grown by a radius, ray and segment tests, union-boundary candidates). It is built by
   the pure static `FishSwimObstacles.from_items(items, catalog, surface_at)` from `PlacedItem`
   and `ItemDefinition` (unusable items, as `PlacementRules` defines them, are skipped) and the
   top uses `PlacementRules.item_top`. `FishSwimWorld.obstacles` carries it next to the tank.
   No Node, no catalog reference is kept by the model. #162 extends the record (a bottom height
   for stacked items) and a cave feature adds an opening to it; neither changes the steering.
2. **Wiring in FishView.** `FishView.setup` takes an `ItemCatalogSource` (new trailing
   argument; the room passes the shared one) and handles `item_added`, `item_changed` and
   `item_removed` next to the tank, substrate and heightmap signals: it rebuilds the whole
   obstacle set from the model and calls `FishSwimSim.set_obstacles`. When the new set has the
   same shape as the old one (a recolour), nothing reaches the simulation, so trajectories stay
   identical. `model_reset`, tank, substrate and heightmap changes build the obstacles inside the
   new world. The catalog is read only when the model has at least one item (lazy load of
   ADR 0012 rule 6 kept). The ghost and the drag preview never reach the model, so never the fish.
3. **Avoidance radii are tuning.** `FishSwimParams` gains a horizontal and a vertical avoidance
   radius: `FishSwimTuning.item_radius_ratio` x adult length, and
   `item_vertical_radius_ratio` x adult length unless `item_vertical_radius_ratio_by_species`
   (a dictionary keyed by species id in `fish_swim_tuning.tres`) has an entry. No `FishSpecies`
   field is added; the species id is catalog data, never a literal in the steering code.
4. **Soft clearance, hard box.** The steering keeps the centre the horizontal radius away from
   every footprint it cannot pass over (repulsion, a go-around side held for a while, braking on
   a ray against the grown footprints, like the glass). An item is passable when its top plus the
   vertical radius lies at or below the band top of the fish at the item; then it is a soft floor
   (climb) and no wall. The centre is clamped out of every box as the last resort in the one
   clamp of the model (`_clamp_position`), which also bounds the contact push. The #35 patience
   relaxes the fish-ahead limit only, never the item brake. With an empty obstacle set no item
   code runs and no random number is drawn, so every #35 trajectory is unchanged.
5. **One recovery target search, item-aware.** `FishSwimLimits.nearest_valid` stays the only
   target search of `begin_recovery`. With obstacles it evaluates a finite candidate set (the
   glass and band clamp of #35, the projections onto and corners of the grown footprints within
   reach, the intersections of overlapping grown footprints and of footprints with the glass,
   the point above a passable item, each in a clearance tier and a tight tier) and picks by the
   key (items crossed by the straight path, other than the items that contain the start; tight
   tier after clearance tier; path length), within `recovery_search_m` (1.0 m). The first key
   value 0 is the normal case (leave the overlapped item only); a value above 0 is the owner's
   sealed-case rule (fewest items, ties shortest, still at most `recovery_max_s`). No candidate
   within reach: no ease, the fish stays and the stuck rule applies. `set_obstacles` starts the
   ease for every fish that is not recovering and whose centre is inside a box, in the step of
   the change; a recovering fish is checked again at the end of its ease (as in ADR 0015 rule 6).
   A fish added with its resting pose inside a box starts the same ease. A pinned fish takes the
   end point of its ease as its new anchor.
6. **Targets are reachable; the stuck filter is line of sight.** Wander, follow and stuck-rule
   targets are accepted only when they are free (outside every grown footprint, or above a
   passable item) and the straight segment to them does not cross the grown footprint of an item
   the fish cannot pass over; a bounded number of draws (`unstick_target_tries`), then a fallback
   away from the blocking items. A gap narrower than twice the radius closes in the grown
   footprints, so a target in it or behind it is never chosen again: this is the "new target
   never in the same gap" filter, with no gap geometry and no timer of its own. An override goal
   is clamped to the nearest free point, as ADR 0015 rule 7 clamps it to the hard limits.

## Alternatives considered

- **Items folded into the bed height (`surface_at`).** Cheap, but the band of a bottom dweller
  would climb every rock (the corydoras must go round the amphora) and walls would become slopes.
- **Physics bodies and ray casts in the scene tree.** Breaks the pure model (ADR 0015 rule 4) and
  the deterministic tests, and costs per frame.
- **A second recovery or escape search for items.** Rejected by the BA decisions on #168: one
  mechanism; the ordering key carries both the normal and the sealed case.
- **Explicit gap detection for the stuck rule.** Needs pairwise item geometry and its own state;
  line of sight against grown footprints gives the same result for any layout, including touching
  footprints and corner pockets.
- **Vertical radius derived from the measured extents.** Ties a tuning value to mesh changes and
  does not give the decided 0.5 for the angelfish exactly.
- **A spatial grid for item queries.** Not needed for 100 items: each fish refreshes a short list
  of nearby items at the neighbour period; a grid is the lever if #49 measures a cost.

## Consequences

- `FishView.setup` gains a trailing `items` argument; callers that pass none get a source that
  loads the shipped catalog on the first item.
- `PlacementRules` exposes its usable-item check (`is_usable`) so both read one definition.
- #162 adds a bottom height to `FishSwimObstacle` and fills it in `from_items`; its tests cover
  stacked shapes. A cave feature adds an opening; `needs_hiding_places` stays unused.
- #49 measures the item cost with the rest of the fish cost.
- If the owner splits #168, the fallback ordering of rule 5 (key above 0) ships with the
  follow-up issue; until then a fish with no clear path stays where it is (no ease).

## Amendment 1: implementation notes (#168)

The steering terms of rule 4 were tuned against the tests; the final shape, all values in
`FishSwimTuning` and `fish_swim_tuning.tres` (ADR 0015 rule 4):

- **Split.** Item steering is in `FishSwimItems` (near-item list, repulsion, go-round side,
  braking ray, target filter with fallback, last-resort clamp), the geometry in `FishSwimObstacle`
  and `FishSwimObstacles`, the item-aware target search in `FishSwimFree`; `FishSwimSim` calls them
  only while the world has items. The glass brake helpers moved to `FishSwimLimits`.
- **Stop line.** Braking and line of sight use the avoidance radius times `item_gate_ratio` (1.05)
  less the escape tolerance `item_escape_depth_ratio` (0.05) of the radius, so the stop line is
  exactly the radius: a gap narrower than twice the radius stays shut at the default tuning and a
  wider one can be threaded. A fish deeper than the tolerance inside the grown footprint swims to
  the nearest free point (`FishSwimFree`, clearance tier, no crossing; free points are the gated
  radius from the boxes; the search is repeated after the fish moved `item_escape_refresh_ratio`
  of its radius). An override goal moved out of the items takes the equally near free point on the
  fish's own side.
- **Faces and corners.** Along a face the fish slides (its wish into the face fades out, the
  push off the face reaches `item_face_push_reach` of the avoid reach, the sideways push goes
  toward the side of the goal seen from the centre of the shape). Items closer than twice the
  radius (plus `item_touch_m`) are one shape, so touching rocks and a gap too narrow to pass are
  one wall and every item of it pushes the same way; on the line to the goal the way of the tank
  middle. At a corner only the sideways part of the push acts unless the way ahead is shut. Pushes
  never exceed `item_push_cap` times their full strength.
- **Closed gap.** A fish whose way to its goal runs through a gap too narrow for it goes round the
  items to its goal (BA decision after review round 1); it never enters the gap.
- **Creep.** Near items a fish swims at most `item_creep_fraction` of its top speed at the radius,
  rising to the full speed at the edge of the reach (`item_creep_zone_factor` times wider while the
  way to the goal is shut), so a fish held back circles close to the item.
- **Radii (owner playtest of #172, BA decision on #168).** Horizontal avoidance radius ratio per
  species: `item_radius_ratio` 0.25 with `item_horizontal_radius_ratio_by_species` angelfish 0.18
  (gap need 2 x ratio x adult length: 1.5 cm neon tetra, 2.75 cm bronze corydoras, 4.32 cm
  angelfish); vertical ratios unchanged (`item_vertical_radius_ratio` 0.3, angelfish 0.5). The
  radius is computed once, in `FishSwimParams.create`; every other path reads `item_radius_m`.
- **Arrival exception.** An override goal that had to be moved out of the items
  (`override_blocked`) does not get the #35 arrival exemption of the stuck rule: the fish is not
  at its real goal, so it hops like any stuck fish.
- **Items the fish passes over.** Line of sight (`segment_blocked`, hence `goal_blocked` and the
  target filter) skips every item whose top plus the vertical radius is within the fish's band, as
  rule 6 says. Such an item is still braked for (stop line, creep, repulsion) until the fish centre
  has climbed to its crossing height: the full clearance plus `item_release_slack` of the vertical
  radius as a dip allowance, but no higher than the top of the band leaves reachable (then a hair
  under the clearance, at least `item_clear_margin` of the vertical radius). Near such an item the
  climb term (`item_climb_weight` 3.0, applied while the fish is below the full clearance) lifts the
  fish and the pull back to its preferred height waits, so it arrives high and does not sink onto
  the item. As a last resort the one clamp of the model lifts a centre that skims over a footprint
  below `item_clear_margin` x vertical radius to the crossing height, at most what the pitch limit
  allows per step, and pitches the fish up with it (a fish in or over an item when it is placed is
  eased out as for a box). The pass-over cost: `passable_mask` and the crossing heights are
  computed once per species for a world and its obstacle set and reused (0.4 us per call with 100
  items). Items it cannot pass over still block line of sight, braking and creep.

## Amendment 2: the pass-over design (#168, after review round 3 of the playtest cycle)

Date: 2026-11-30. Replaces the bullet "Items the fish passes over" of Amendment 1 and the passable
rule of rule 4. Everything else of this ADR and of Amendment 1 stays.

### Why

Three fixes of the pass-over behaviour each created a new problem, because pass-over was spread
over four mechanisms that fought each other: a climb weight added to the wish in a 29 cm zone
around every low item (whether or not the fish was going over it), the depth pull-back held in
that zone, a brake until a crossing height, and a last-resort clamp that wrote `next.y` and
`travel_pitch` directly. The result broke the #35 smoothness caps (pitch steps of about 40 x
`pitch_rate_max`, vertical speed steps of about 16 x `accel_max`, corydoras at river stones) and
pinned the angelfish near the band top in `tank_medium_1` (0.227 m against a 0.188 m control).
The design below has one decision (cross or go round), one vertical term (a pitch floor that only
exists while the fish crosses), and a last-resort clamp that never lifts.

### Decision

1. **Passable and crossing height (per species, cached as now).** An item is passable for a fish
   when `top + r_v <= band_top - band_inset_m`, `band_top` being the band top of the fish at the
   item (the height the steering can reach: `ahead_high` is the band less `band_inset_m`). The
   crossing height is `c = min(top + r_v * (1 + item_cross_slack), band_top - band_inset_m)`, so
   `c >= top + r_v` always: the Definitions line (centre minus `r_v` at or above the top) is the
   requirement, `c` the aim. Impassable items behave exactly as today.
2. **Commitment: one decision per fish and item.** `FishSwimItems.update_crossing(world, f, pos)`
   runs every substep (only while `f.items` is not empty), before `forces`, for every passable item
   of the near list. With `gate = r * item_gate_ratio`:
   - `e`: the horizontal distance along the heading `(sin yaw, cos yaw)` to the footprint grown by
     `gate` (`line_span`; 0 when the plan point is inside it); when the ray misses, the plan
     distance to that grown footprint.
   - `lag = speed * pitch_response_s` (distance covered while the pitch catches up);
     `y_pred = y + speed * sin(travel_pitch) * pitch_response_s` (height after that lag);
     `reach_y = max(speed * look_ahead_s, 2 * body_length)` (as in `_update`);
     `room = atan2(max(room_high - (top + r_v), 0), reach_y)` with `room_high` = `ahead_high`
     (`hard_high` while overriding): the room pitch at the requirement line, the smallest the room
     clamp of `_update` allows on the way up to it.
   - `able(fraction)`: `y_pred + tan(min(fraction * pitch_limit, room)) * max(e - lag, 0) >= top + r_v`.
   - **Commit** when not refused (below) and either (a) over: the plan point is inside the grown
     footprint and `y >= top`; or (b) ahead: the heading ray hits the grown footprint within
     `H = r + item_avoid_reach_bl * body_length + lag + max(top + r_v - y_pred, 0) / tan(min(item_cross_pitch_fraction * pitch_limit, room))`
     (a zero pitch with a positive need: no commit) and `able(item_cross_pitch_fraction)` holds.
     Each substep in which (a) or (b) holds sets `cross_until[uid] = clock + item_cross_hold_s`.
   - **Abort** a commitment while the plan point is outside the grown footprint and `able(1.0)`
     fails (the full pitch limit no longer reaches the line before the edge): remove it and set
     `cross_refused_until[uid] = clock + item_cross_hold_s`. The gap between the planning fraction
     and the full limit is the hysteresis.
   - **Release** when `clock > cross_until[uid]` and the plan point is outside the grown footprint.
   - A commitment over the footprint is never aborted: the fish is above the top and climbs.
   No random number is drawn. The state is `cross_until` and `cross_refused_until`
   (`Dictionary[String, float]` on `FishSwimMember`, keyed by item uid like `around_until`), cleared
   by `set_obstacles` (a fish over an item re-commits by (a) in the next substep).
3. **What a committed item does.** Nothing horizontal: no repulsion, face fade, hold, go-round
   side, brake (`free_ahead`) or creep (`creep_cap`). Vertically it sets a **pitch floor**
   `floor = atan2(c - y_pred, max(e - lag, item_cross_run_bl * body_length))`, clamped to the pitch
   limit; with several committed items the largest. In `_update`, after `pitch_want` is computed
   from the wish and clamped to the pitch limit and **before** the room clamp:
   `pitch_want = maxf(pitch_want, floor)`. Then the room clamp and `_steer_pitch` as today, so the
   pitch rate cap, the pitch response, the pitch limit and the band room apply to the climb as to
   any steering. The floor aims at `c` at the grown edge and, over the item, holds the fish at `c`
   with the gain of one run; `y_pred` damps it, so a fish descending onto an item levels off
   before it, not after. The depth pull-back, the wish and the speed are not touched: above `c`
   the floor is negative and the fish keeps its own height; after the release the pull-back takes
   it back to its preferred height at the normal rate.
4. **What a passable item does when not committed.** While `y < top + r_v` it is an obstacle with
   the full impassable treatment (repulsion, sides, brake, creep, strength 1); at or above
   `top + r_v` it does nothing. This replaces `weight()` and the `clearance` brake height:
   `FishSwimItems.is_obstacle(f, k, y)` is the one predicate for `forces`, `free_ahead`,
   `creep_cap` and the dart room check. Line of sight (`segment_blocked`, `goal_blocked`, the
   target filter) keeps skipping passable items (rule 6 unchanged): a fish that cannot commit
   because it is too low and too close goes round the item as round any other. `target_ok` lifts
   a target over a passable item to `c` instead of `top + r_v`.
5. **Last-resort box clamp (`push_out`) never lifts and never touches the pitch.** It acts on the
   box itself (no grown footprint, no clearance band):
   - centre already inside a box (being eased out, or placed on): left alone, as today;
   - `next` inside a box and `f.position` was over that footprint at `y >= top`: the fish may not
     sink into it, `next.y = maxf(next.y, minf(f.position.y, top + item_tight_margin_m))`;
   - `next` inside a box from the side: the shortest horizontal way out to the face plus
     `item_tight_margin_m`, clamped to the glass (as today); `y` unchanged.
   Invariant: after `push_out`, `next.y <= maxf(next_in.y, f.position.y)` and `travel_pitch` is
   unchanged. The upward branches (lift to the crossing height, lift onto the top, `_skims`) are
   removed. The clamp is reached only when the steering failed; the tests below make that rare.
6. **Unchanged guarantees.** With an empty obstacle set no item code runs (all calls stay behind
   `not f.items.is_empty()` or `not obstacles.is_empty()`) and no random number is drawn, so every
   #35 trajectory is identical. The gap rules (stop line, closed gap, go round, target filter) do
   not change: they concern impassable items and non-committed passable items below the line,
   exactly as before. Recovery, the stuck rule and patience are unchanged.

### Tuning (`FishSwimTuning` and `fish_swim_tuning.tres`)

| Change | Property | Default | Meaning |
| --- | --- | --- | --- |
| remove | `item_climb_weight` | (3.0) | replaced by the pitch floor |
| remove | `item_clear_margin` | (0.93) | the clamp no longer lifts; the passable rule uses `band_inset_m` |
| rename | `item_release_slack` to `item_cross_slack` | 0.15 | crossing height `c` is this share of `r_v` above the line |
| add | `item_cross_pitch_fraction` | 0.6 | share of the pitch limit a fish plans its climb with when it commits |
| add | `item_cross_run_bl` | 1.0 | shortest run (body lengths) over which the floor aims at `c` |
| add | `item_cross_hold_s` | 1.0 | a commitment or a refusal is kept this long |

Reused: `band_inset_m`, `item_gate_ratio`, `item_avoid_reach_bl`, `item_tight_margin_m`,
`pitch_response_s`, `look_ahead_s`. `item_creep_zone_factor` keeps only its near-list and
goal-blocked creep roles. The species values are unchanged (pitch limits 25, 30 and 20 degrees).

### What can and cannot be guaranteed

- Hard (by construction): the travel pitch changes only in `_steer_pitch`, so
  `|delta travel_pitch| <= pitch_rate_max * h` in every step, recovery included; items never raise
  `y` above the motion along the travel direction; no centre enters a box from outside.
- Kinematic: the vertical speed is `speed * sin(travel_pitch)` apart from the hard clamps, so its
  change per second is at most `accel_max * sin(pitch_limit) + speed * pitch_rate_max`. This is
  the bound the #35 steering obeys; "vertical acceleration <= `accel_max`" alone is not a #35
  property (neon tetra at top speed: 0.124 + 0.184 = 0.31 m/s^2 against an `accel_max` of
  0.29 m/s^2), so the tests use the kinematic bound and check it on a no-item control first.
- Steering result (tested, not clamped): the clearance over a footprint of at least
  `0.9 * r_v` (`ItemRig.clip_problem`) and at least `r_v` once on the pass-over run. If the tests
  show the steering cannot hold it at 1/30, 1/60 and 1/144 s, the developer reports it; moving
  pass-over to its own issue is then an owner decision, not part of this design.

### Tests (the tester writes them first)

1. Pitch rate: `|delta travel_pitch| <= pitch_rate_max * dt + 1e-6` in every step, added to the
   shared caps checker of `fish_swim_rig.gd` (so the #35 runs check it too) and run on the item
   runs: corydoras at river stones in the large tank (the review repro), the tetra pass-over run,
   the angelfish amphora run in `tank_medium_1`, the 10-item runs.
2. Vertical acceleration from `FishSwimState.velocity`:
   `|delta velocity.y| / dt <= accel_max * sin(pitch_limit) + max(speed before, after) * pitch_rate_max + 1e-6`,
   in non-recovering steps and not in the step after one, same runs; the no-item control of each
   run must pass first.
3. Items never lift: `velocity.y <= maxf(speed * sin(travel_pitch), 0) + 1e-6` in every
   non-recovering step of the item runs. Unit tests of `push_out`: entering a box from above stops
   at `top + item_tight_margin_m` and never above the previous `y`; from the side it moves
   horizontally only; `travel_pitch` unchanged in both.
4. Depth distribution: angelfish in `tank_medium_1` with the amphoras against the no-item control
   (same seeds and length): mean centre height within 0.01 m of the control, standard deviation
   of the height at least half the control's, share of samples within `band_margin_m` of the band
   top at most the control's plus 0.1.
5. No clipping: `clip_problem` (0.9 `r_v`) and no centre inside a box on the pass-over run and its
   twin at 1/30, 1/60 and 1/144 s; the pass-over criterion (detour at most one adult length, one
   sample at least `top + r_v` over the footprint) unchanged.
6. Go round when the climb is not possible: a neon tetra low in its band, started one body length
   from the grown footprint of a passable box and heading at it, never has its centre over the
   footprint below `top + 0.9 * r_v`, never inside the box, and is not slower than 5 percent of
   its top speed for more than 6 s.
7. No bobbing: on the item runs at most 2 sign flips of the pitch rate (above 5 percent of
   `pitch_rate_max`) within 1 s per fish, the same count holding on the no-item control.
8. Passable rule and crossing height pinned from the resource (rule 1 formulas), tuning pins for
   the table above (removed properties absent), and the #35 suites unchanged (empty set).

### Notes on the tests (Amendment 2, after the tests at 2f6bb87)

- Test 7 (bobbing): the no-item controls already show up to 5 pitch-rate sign flips in 1 s, so
  each item scene is held to at most `max(2, worst count of its no-item control)`; the tetra
  pass-over run stays at 2 or fewer.
- Test API, kept stable: `FishSwimItems.passable_mask(world, params)` and
  `FishSwimItems.clearance(world, params, index)` (the crossing height `c`) keep their names;
  `FishSwimItems.target_ok(world, f, target)` with `checked` (lifted to `c`) as today. The
  commitment gets one read-only seam, `FishSwimSim.is_crossing(uid: String, item_uid: String) -> bool`
  (true while the fish is committed to that item), so commit, abort and release can be tested
  through the simulation without reaching into `FishSwimMember`.
- Test 2 and 3: `accel_max` is the per-fish `FishSwimParams.accel_max` (top speed /
  `accel_ramp_s`); the lift check may take the larger of the pitch before and after a step, with a
  tolerance of 1e-5 m/s (the 32-bit position rounding over the smallest step is below 1e-5 m/s).

### Implementation notes (Amendment 2, developer)

Deviations the tests forced; the design above is otherwise implemented as written.

- **Commitment guards.** The plain rules clipped the corydoras scene (255 steps under `top + 0.9 r_v`).
  Commit (a) in the grown ring (outside the footprint itself) also needs `able(planned)` measured to
  the footprint edge; over the footprint at `y >= top` it always commits. Commit (b) also needs that
  the floor itself lands at the line at the grown edge: `y_pred + max(c - y_pred, 0) * clamp((e - lag)
  / max(e - lag, item_cross_run_bl * body_length), 0, 1) >= top + r_v` (with a short run the floor is
  shallower than `able` assumes).
- **Recovery trigger.** `item_clear_margin` is gone, so the recovery search and the placed-on-fish
  check use the box itself (`clipped(point, 0)`): a fish over a footprint is not eased out.
- API: `is_obstacle(world, f, k, y)` takes the world (it reads the item); `FishSwimItems.speed_cap`
  joins braking and creep and `apply_floor` applies the floor (the simulation file stays under the
  line limit).

### Notes after the implementation review (Amendment 2, ddc0ecf)

- **Pitch floor (replaces the floor formula of rule 3).** The minimum run applies only in the
  holding regime. With `d` the distance along the heading to the footprint grown by `gate`
  (outside it), or the plan distance to the box footprint (inside the grown ring):
  - holding, when `y_pred >= c` or the plan point is over the box footprint:
    `floor = atan2(c - y_pred, item_cross_run_bl * body_length)`;
  - climbing, otherwise: `floor = atan2(c - y_pred, max(d - lag, 0))`, so the fish aims at `c`
    at the edge itself. A steep result is clamped to the pitch limit, and `_steer_pitch` rate-limits
    it as before.
  The straight-line landing estimate (`_lands`) is dropped. Commit and abort use `able()` only,
  with the same `d`, `y_pred`, `lag` and `room` as the floor (rule 2, with `d` in place of `e`).
- **No flapping in one substep.** Commit and abort read the same `d`. Because
  `item_cross_pitch_fraction <= 1`, `able(planned)` implies `able(1.0)`, so a commitment made in a
  substep is never aborted in the same substep. A commitment made in the grown ring ("over" by (a))
  uses the same `d` as its abort check.
- **Open gap (Amendment 1, "a wider one can be threaded").** When the heading passes between two
  grown footprints that do not touch, neither item holds the fish (no `hold`, no full push). Only
  the sideways part of the corner pushes acts, and it points toward the middle line between the two
  footprints. Braking uses the grown footprints along the actual ray only. So an off-axis approach
  is centred on the gap axis and is never pushed back as if the gap were closed.
- **Open owner choice: low items near the band top (angelfish over the clay amphora in
  `tank_medium_1`, `top + r_v` = 0.230 m, band top 0.2325 m).** Both options below are technically
  sound. Option A is rule 1 as written. Option B uses the band top without `band_inset_m` in the
  passable rule and in `c`, and while a fish is committed the room clamp of `_update` uses the band
  top (`vert.max_y`) instead of `ahead_high`. That stays inside the #35 band clamp (band plus
  `band_margin_m`), and the 0.9 `r_v` clearance leaves 8.5 mm below `c`.

### Implementation notes after the owner decision (Amendment 2, developer, second pass)

- Owner option B is in: the passable rule and `c` use the band top without `band_inset_m`.
- Floor, commit and abort follow the review notes (`_lands` is dropped; holding and climbing
  regimes; one `d`).
- **Open gap.** `FishSwimItems._open_gaps` marks the two items of a pair whose footprints are more
  than twice the avoidance radius apart when the gap middle lies ahead of the heading or of the
  way to the goal. Marked items neither hold, push, slow (`creep_cap`) nor count for `blocked`; the
  sideways push toward the middle line is `item_around_weight * clamp(offset / (0.25 r), -1, 1)`
  (a steeper gain oscillated between the glass walls; the glass avoidance of the #35 steering pushes
  a fish in the 10 cm deep medium tank toward -z, so the push must beat it within the 4.3 mm
  corridor). `FishSwimMember.gap_marks` carries the marks to `creep_cap`.
- **Open: closed gap with a passable item.** A wandering angelfish at its preferred depth
  (0.188 m) cannot commit to the amphora (line 0.230 m): even with the room clamp ignored the
  planned climb (0.6 of the pitch limit) needs a run of about 0.2 m, more than the tank leaves.
  Crossing needs a run-up before the stop line, which the notes do not describe.

## Amendment 3: climbing pass-over split out to #173 (#168)

Date: 2026-11-30. Owner decision on #168
([comment 7282021117](https://github.com/PeterSallai90/cozy-aquarium/issues/168#issuecomment-7282021117)),
BA decisions 7282049079, 7282049597 and 7282050171. This amendment supersedes rules 1 to 4 of
Amendment 2, its tuning table, its notes on the floor, commitment and flapping, and the owner
choice (option B) recorded there. Rule 5 of Amendment 2 (`push_out`), its test notes on the
kinematic bounds, and the open-gap note stay.

### Why

Five rounds of reactive climbing terms traded clearance, bobbing and crossing against each other.
The fish's vertical motion runs through a lagged (0.6 s), rate-capped pitch, and the depth
pull-back works against any climb. A crossing that holds all three needs the crossing height to be
planned for the whole leg, which is new design work. #168 ships without climbing; #173 [B24d]
carries it.

### Decision

1. **Passable rule.** An item is passable for a fish when it lies below the fish's whole reachable
   band: `band_min - band_margin_m >= top + r_v`, where `band_min` is the smallest band bottom of
   the fish over the item's footprint grown by `r` (sampled at the centre and the four grown
   corners; the bed is flat between samples in the tests, as in #35). The #35 band clamp
   (`_clamp_position`, band less `band_margin_m`) then keeps the centre at or above `top + r_v`
   over the item by construction: no climb, no floor and no new vertical term. `passable_mask`
   keeps its name and its per-species cache.
2. **Every other item is an ordinary obstacle.** This includes a low item that reaches into the
   band. The fish goes round it with the full Amendment 1 treatment (repulsion, sides, brake,
   creep, gap rules, target filter, line of sight). A passable item is still an obstacle while
   the fish is below `top + r_v` (`is_obstacle`). That only happens outside the band clamp: a fish
   in the recovery ease, or one that is outside its band after a world change.
3. **Override fish.** An overriding fish ignores its band (ADR 0015 rule 7), so rule 1 does not
   protect it. For it the line-of-sight mask (`refresh`, `target_ok`, `free_hop`) treats no item as
   passable, so an override goal is never reached through the space over a low item.
4. **Removed.** The commitment (`update_crossing`, `cross_until`, `cross_refused_until`,
   `FishSwimSim.is_crossing`); the pitch floor (`cross_floor`, `apply_floor`, `_able`, `_run`);
   the crossing height (`clearance`, `_clears`) and the target lift in `target_ok` (a target
   blocked by any item is rejected); option B's band-top passable rule; and the tuning
   `item_cross_slack`, `item_cross_pitch_fraction`, `item_cross_run_bl` and `item_cross_hold_s`.
   `item_climb_weight`, `item_clear_margin` and `item_release_slack` stay removed.
5. **Kept.** `push_out` never lifts and never writes the pitch (Amendment 2 rule 5). The open-gap
   centring of 419a5f7 (`_open_gaps`, the `skip` mask of `free_ahead`, `gap_marks`) stays, with
   two corrections:
   - **Ray test.** A pair is marked only when the ray along the way (heading, or the way to the
     goal) from the fish crosses the open part of the segment between the two nearest points,
     shrunk by `r` at each end, within the reach. "Middle in the forward half-plane" alone can mark
     an item that also closes a narrow gap with a third item, and then the fish is not held off it.
   - **Box brake.** A marked item still brakes for its box. `free_ahead` uses
     `brake_distance(plan, dir, item_tight_margin_m, 0)` for it instead of skipping it, as for a
     fish pressed deep into an item.

   The literals 0.8 (the most the way may point along the gap axis) and 0.25 (the centring gain
   as a share of `r`) become `FishSwimTuning` values: `item_gap_axis_cos` 0.8 and
   `item_gap_centre_ratio` 0.25 (ADR 0015 rule 4). The width tolerance 1.0e-4 m becomes a named
   constant.
6. **Unchanged guarantees.** With an empty obstacle set no item code runs and no random number is
   drawn. The gap rules, the no-route case (BA decision 7282050171: calm, never in the gap, never
   inside an item), recovery, the stuck rule and patience are as in Amendment 1.

### Tests

Amendment 2 tests 1 (pitch rate), 2 (kinematic vertical acceleration), 3 (items never lift and the
`push_out` unit tests), 5 (`clip_problem` and never inside a box, now also on the 10-item runs) and
7 (pitch-rate flips at most `max(2, control)`) stay. Test 4 (depth distribution) stays as a guard
that no vertical item term comes back. Test 6 (too close to climb), the commitment suite and the
0.8x two-amphora crossing move to #173. Test 8 changes to rule 1, and the tuning pins change to the
removed and added properties. The tetra-over-stone criterion asserts
`band_min - band_margin_m >= top + r_v` from the model first (BA decision 7282049597).

### For #173

Start from planning the crossing height when the target is picked. When the straight way to a
target crosses a low item that reaches into the band, the leg gets a target height of at least the
crossing height. The fish then climbs with the normal seek slope (`wander_weight`, the slope over
`max(flat, 3 body lengths)`) from far off, instead of a floor in the last centimetres. Amendment 2
and its notes record what did not converge and why: the late commitment, the floor regimes, the
band-top ceiling of option B, and the bobbing against the depth pull-back. The Amendment 2 test
checklist (1 to 8) is the starting point for #173's tests.

### Implementation notes (Amendment 3)

- **Ray test window.** The ray of rule 5 is tested against the whole open segment between the two
  nearest points, not the segment shrunk by `r` at each end. With the shrunk window a gap of 1.25 x
  the need leaves a window of 0.5 `r`: a cruising fish that is a little off the axis is never marked,
  so it is never centred and circles in front of an open gap (the cruising angelfish and the
  three-item tests). With the whole segment the fish heading at the gap is marked and centred by
  `item_gap_centre_ratio`; the box brake still stops it at the face of either item. A fish heading
  at a closed gap next to an open one still crosses no open segment and is held off as before.
- **Override line of sight.** `sight_mask` returns an all-zero mask while the fish is in the override
  mode; `passable_mask` itself is per species and cached, as before.
- **A fish over an item it cannot pass over.** (Updated after the review of 5b02e0b, D1 and D2.)
  An item can land under a fish that hovers above it, at or above `top + r_v` but with a band that
  reaches lower than that. "Always an obstacle" then froze the fish (the brake distance inside the
  grown footprint is 0). No fish may ever be held at speed 0 inside the grown footprint of an item
  it cannot pass over. Each case has one way out, all pure steering:
  - **Recorded (landed under).** `note_landed` (`set_obstacles`, a new fish) records an item the
    fish cannot pass over when the fish is inside the footprint grown by the gated radius and at
    or above `top + r_v`. `item_over_margin_ratio` is removed: the descent stop below replaces the
    room it gave. While the record holds, `is_obstacle` is false and `is_over` applies: the item
    pushes the fish off sideways but does not hold, slow or brake it. The record is dropped when
    the fish leaves the footprint grown by the gated radius, not the bare footprint, so the item
    never turns back into an obstacle around a fish that is still inside the stop line.
  - **Descent stop.** While the plan point of a recorded fish is over the bare footprint, its
    descent stops at `top + r_v`. In `_update` the room clamp uses `max(room_low, top + r_v)` as
    its low end, so the fish levels off smoothly. As the last resort, `_clamp_position` sets
    `next.y = max(next.y, min(f.position.y, top + r_v))`. This never lifts, so Amendment 2 rule 5
    holds.
  - **Not recorded, in the grown ring.** For an item the fish cannot pass over, the escape rule of
    Amendment 1 applies at every height, not only below `top + r_v`: deeper than
    `item_escape_depth_ratio` in the grown footprint, the fish swims to the nearest free point and
    is braked only by the box. A fish arriving from the side is stopped at the stop line, so it is
    never that deep. Only contact pushes, starts and world changes put a fish there.
  - **Not recorded, over the bare footprint below `top + r_v`** (an item landed under a fish that
    was too low): the recovery ease. Its trigger for items the fish cannot pass over is the box
    grown upward by `r_v` (`clipped(point, r_v)`), not the box itself.
  - Consequences of "never over" for the other parts of the steering: `segment_blocked` and
    `target_ok` treat an item the fish cannot pass over as blocking at every height (the mask is
    per species and band, not per height), and a contact push between fish (`keep_off`) never
    carries a fish onto the footprint of such an item.

## Amendment 4: routes round items when the goal is out of sight (#168)

Date: 2026-11-30. Extends rule 6 and the "Closed gap" note of Amendment 1. Amendment 3 stays.

### Why

Since a fish may no longer swim over an item that reaches into its band (Amendment 3, review B1),
it has to go round every such item in the plan. The steering has no notion of a route. It goes
round with local terms (repulsion, a go-round side held for `item_around_hold_s`, creep) and
accepts only targets in a straight line of sight. Two #168 criteria fail at 654ce7d, and both
come from this missing route, not from a sealed pocket:

- **Angelfish at two catalog amphoras, 0.8 x gap, override goal behind them.** (Corrected after
  the review of 5b02e0b.) This is not a shape in open water. The pair with the closed gap spans
  z = +-0.0973 at its outer faces and +-0.120 grown by the gated radius, wider than the water the
  angelfish may use (soft limit +-0.0892 in the large-tank fixture, +-0.0392 in `tank_medium_1`).
  So the shape is a wall from glass to glass, no route round exists, and the planner finds none
  even with `item_route_max_ratio` 1000 and 10 000 nodes. Before review B1 the fish left over a
  corner, which is now forbidden. The test becomes a no-route case (code-review ruling): calm,
  never in the gap, never inside, never over, no heading flips, no slow streak over 6 s. The case
  "0.8 x gap with a route round" is covered by the channel slabs and the pocket probe.
- **Angelfish, 10-item run, mean cruise 0.134 against 0.28.** In pockets between dense clusters
  and the glass almost no random target is in a straight line of sight, so every pick falls back
  to a point a few millimetres away. More draws (80) do not help, because the filter, not the
  sampling, rejects the targets.

Only the second is the missing route (the straight-sight target filter); the first is a no-route
layout. Neither is the #171 case. #171 owns a fish inside a dropped item with no clear way
out (the fewest-items fallback) and the 100-item stress run. A pocket with an exit is #168's
"goes round, does not get stuck".

### Decision

1. **Route planner, pure and static.** `FishSwimRoute` (`game/systems/fish/fish_swim_route.gd`,
   RefCounted, no Node) plans in the plan view:
   `plan(world, params, tuning, mask, from: Vector2, to: Vector2, out: PackedVector2Array) -> bool`.
   - **Vertices:** the convex corners of the free space for the fish. These are the corners of
     every footprint, grown by `r * item_gate_ratio * (1 + item_route_margin_ratio)`, that lie
     outside every other such grown footprint and inside the soft glass limits. Add the
     intersections of these grown edges with each other and with the soft glass lines that are
     convex corners of the free space. This is the boundary set `FishSwimFree._candidates` already
     builds; share that code rather than copying it.
   - **Edges:** two vertices (or `from`, `to`) are joined when the straight segment does not
     cross a footprint grown by the gated radius of an item that is not passable in `mask`
     (`segment_blocked`, plan only, as for line of sight; the margin keeps a leg along a corner
     visible).
   - **Search:** A* with the straight-line distance as heuristic. Only items within
     `recovery_search_m` of the from-to segment supply vertices. At most `item_route_max_nodes`
     expansions; vertex indices break ties, so the result does not depend on the item order.
   - **Result:** `out` gets the waypoints, without `from` and with `to` last. The function returns
     false when there is no route within the node limit or when the route is longer than
     `item_route_max_ratio` times the straight distance.
   - A closed gap (narrower than `2 r`) is inside the grown footprints, so no route goes through
     it. The gap rules hold by construction, as for line of sight.
2. **Steering follows the route.** A fish whose seek goal (cruise target, override goal or detour
   hop; not the escape goal, which is the nearest free point) is not in sight (`goal_blocked` from
   `refresh`) plans a route to that goal's plan position. It stores the waypoints on
   `FishSwimMember`: `route: PackedVector2Array`, `route_index: int`, `route_goal: Vector3`.
   - **When it plans:** in `refresh` (every `neighbour_period_s`), when the goal is blocked and the
     route is empty, was planned for another goal, or its next waypoint is no longer in sight.
   - **What it seeks:** in `_update`, while a route is set, the seek direction points at the next
     waypoint (height of the real goal, so the vertical wish is unchanged).
   - **When it moves on:** to the next waypoint within `item_route_reach_bl` body lengths, or as
     soon as the waypoint after it (or the goal) is in sight. It drops the route when the goal is
     in sight.
   - **Unchanged:** arrival, the stuck rule, the override arrival exemption and `target_reach_m`
     still use the real goal. Repulsion, braking, creep, the go-round side and the open-gap
     centring stay as they are; with a visible waypoint the go-round side rarely acts.
   - No route found: the fish keeps the local go-round terms as today, and the stuck rule applies.
3. **Targets need a route, not a straight sight line.** `target_ok` (wander, follow and stuck-rule
   targets, hops) accepts a free target when it is in sight or when `FishSwimRoute.plan` finds a
   route to it. The accepted route is stored for the fish, so it is not planned twice. "A new
   target never in the same gap" still holds: a target in or behind a closed gap is not free, or
   has no route through the gap. `fallback` is used only when none of the
   `unstick_target_tries` draws has a route. A fish with no route to any draw is in a sealed
   pocket: the no-route case of #168 (calm, never in a gap, never inside an item) or #171.
4. **Line of sight for override fish** stays as in Amendment 3: no item counts as passable.
5. **Cost and determinism.** Planning runs only for a fish whose goal is out of sight, at most once
   per `neighbour_period_s` per fish, and for target picks. With 10 items that is at most about
   40 vertices, each expansion testing a segment against the near items. No random number is
   drawn by the planner, so the stuck rule's draws are the same as before. With an empty obstacle
   set nothing runs (the no-items guarantee). #49 measures the cost with 100 items; the node limit
   and the `recovery_search_m` window are the levers. #171 builds its fewest-items fallback on the
   same planner (crossing cost instead of blocking).

### Tuning (`FishSwimTuning` and `fish_swim_tuning.tres`)

| Property | Default | Meaning |
| --- | --- | --- |
| `item_route_margin_ratio` | 0.1 | route corners lie this share of the gated radius further out than the stop line |
| `item_route_reach_bl` | 0.5 | a waypoint counts as reached within this many body lengths |
| `item_route_max_ratio` | 3.0 | a route longer than this times the straight distance is not taken |
| `item_route_max_nodes` | 64 | expansions of one route search |

### Tests

- **Unit (`test_fish_items_route.gd`, pure `FishSwimRoute`):**
  - goal in sight: empty route;
  - one box between: two corners on the shorter side, every leg clear of the gated footprints;
  - two boxes with a 0.8 x gap: no leg crosses the gap; with a 1.25 x gap: straight;
  - an item touching the glass: no route on the glass side;
  - a sealed pocket: false;
  - the route is longer than `item_route_max_ratio` times the straight distance: false;
  - the same route for the obstacles in reverse order;
  - an empty set: no vertices.
- **Steering:**
  - the 10-item angelfish run stays as written; the two-amphora 0.8 x test becomes the no-route
    case above (calm, never in the gap, never inside, never over, flips 0, slow streak at most
    6 s);
  - add a pocket probe: an angelfish in a hand-built pocket of items and glass with one exit of
    1.5 x its need leaves the pocket (centre outside the pocket rectangle) within 20 s, never over
    or inside an item, never in a gap under its need;
  - stuck-rule targets in that pocket are at least one body length from the fish.
- **10-item run precondition:** for each species the seeded layout (seed 4242) leaves the free
  space connected. `FishSwimRoute.plan` from every fish's start to the band centre of the tank
  middle succeeds (or to the nearest free point if the middle is covered). A failure is a fixture
  problem, reported as such, not a steering failure.
- **Pins:** the four tuning values, and the #35 suites unchanged.

### Confidence and what is not promised

The geometry is exact and is tested on its own. The steering part is the seek of a visible goal,
which already passes the open-water and gap tests. Failure 1 turned out to be a no-route layout
(see Why). For failure 2 it depends on the layout: if the seeded 10-item layout leaves
regions of the angelfish tank with no way out, no steering meets the cruise bound there. The
precondition above makes that visible. Changing the seed or the layout is then a BA decision on
the acceptance criteria.

### Implementation notes (Amendment 4, developer)

Deviations from the text above, each found by a test:

- **Route mask for an override fish.** The route is planned and followed with the species mask
  (`passable_mask`), not the all-zero line-of-sight mask of rule 4. With the zero mask the tetra
  override run over a low stone (`test_fish_items_avoid`, the pass-over tests) planned a detour
  round a stone it may swim over. `goal_blocked`, `target_ok` and `free_hop` keep the zero mask for
  an override fish, so an override goal is still not accepted through the space over a low item.
- **`goal_blocked` and the route are computed for every refresh** of a world with items, also when
  no item is near the fish, so a route to a goal behind a far item is planned before the fish
  reaches the reach of that item.
- **Ends of a leg.** A leg that ends at the start or the goal is also tried backwards. An end deeper
  than `item_escape_depth_ratio` inside a grown footprint (an escaping fish, an override goal near
  an item) then only counts the box itself, as the start does in the line of sight.
- **Routes through an open gap are not followed.** A route whose leg crosses the open part of a gap
  between two items (`FishSwimRoute.threads_gap`) is stored with `route_off` and the fish seeks the
  real goal, so the gap steering of Amendment 1 (heading ray, centring, box brake) takes it through.
  A corner-to-corner leg runs about 2 mm from one face of a gap of 1.25 x the need, and a fish that
  follows it brushes the face (`test_fish_items_three`, the cruise test in `test_fish_items_gaps`).
  Waypoints in the middle of the gap, an entrance waypoint a lead before the mouth and pure pursuit
  along the leg were tried and each broke one of the two tests, so they are not in. The route is for
  the closed shapes and the pockets.
- **Waypoint skipping** uses the species mask and the real in-sight test (`item_route_reach_bl` or
  the waypoint after it in sight, as in the text). `forces` keeps the real goal, as in the text.
- **Stuck-rule targets.** `target_ok` takes a `min_distance`; the stuck rule (`_unstick`, non-override
  paths) asks for one body length, so it never picks a target a few centimetres away in a pocket.
  `fallback` no longer returns the nearest free point for a fish that is merely outside the soft
  glass limits (only for one inside a grown footprint) and tries eight directions at three lengths for
  a free point with a route at least one body length away, then the first such point, then the old
  single point.
- **`FishSwimFree`.** The edges of the grown footprints, the glass lines and their crossings are now
  `edge_list`, `rim_list` and `edge_crossings`, shared with `FishSwimRoute`; the order of the
  candidates of `_candidates` changed (crossings come after all the corners).
- **Vertices** are the corners of the grown footprints and the crossings of grown edges with each
  other and with the soft glass; they are sorted by position and merged within 1 micrometre, so the
  item order does not matter. Only items within `recovery_search_m` of the middle of the from-to
  segment (plus half its length) supply vertices; every item blocks.
- **`fallback` returns the nearest free point of the fish itself** only when the fish is inside a
  grown footprint or its height is off; a fish that is merely outside the soft glass limits looks for
  a target like any other. It returns the plain point away from the items (no unrouted far point) when
  no candidate has a route: an unrouted target behind a wall made fish press against it.

### Known remaining failures at the end of the implementation

- `test_fish_items_route`, angelfish, "same wall, ratio lifted": the wall reaches z = 0.1 and the
  soft glass limit of the angelfish in the large tank is 0.0892, so no route exists inside the water
  the fish may use. The test has no `route_problem` precondition for this species.
- `test_fish_items_gaps` (two amphoras, 0.8 x need, angelfish) and `test_fish_items_crossing`
  (depth distribution, angelfish at amphoras): the two amphoras with the closed gap span z = +-0.098,
  wider than the angelfish can reach (0.0892 soft, 0.1 hard, large tank; 0.039 / 0.05 in the medium
  tank), so the shape is a wall from glass to glass and no route round exists.
- `test_fish_items_layout` (corydoras, angelfish): the 10-item fixture problem (BA decision on
  #168, comment 7291161058).
- `test_fish_items_long`: items dropped at a change landing on or under a fish (events 0.1 to 0.4 s
  after a change); the BA rule of rejection-sampled changes covers it.

### Notes after the review of 5b02e0b (Amendment 4)

- **Open-gap legs (`threads_gap`, `route_off`).** The open-gap steering takes over from the route
  only where it is defined, and only on the leg that threads the gap. `route_off` is evaluated in
  `seek_point` for the current leg (fish to next waypoint) only, not for the whole route at
  planning time. It is true only when that leg crosses the open segment of a pair that
  `_open_gaps` would mark from the fish's position: width more than twice the radius, both items
  within `r + item_avoid_reach_bl` body lengths of the fish, and the leg's direction pointing along
  the gap axis by at most `item_gap_axis_cos`. `_open_gaps` and `threads_gap` share one predicate
  for this. Otherwise the fish follows the route. As built at 5b02e0b the test had no width or
  distance limit, and one fish had `route_off` set 42 to 89 percent of the time.
- **Route masks.** `target_ok` accepts an override fish's target with the zero mask (no item
  passable); `_refresh_route` plans and follows with the species mask. This is intended. Acceptance
  is the stricter test, and following with the species mask finds the same route or a shorter
  one, over items the fish may swim over (Amendment 4 developer notes).
- **Climb slope while routing.** The vertical wish divides the height difference by the remaining
  route length (to the next waypoint plus the rest of the route to the goal), with the
  `3 x body length` minimum, not by the distance to the next waypoint. That length is continuous
  across waypoint changes and equals the straight distance without a route, so the fish changes
  height as it would without items and does not reach the goal height at the first corner.
- **Cost, flagged for #49 and #171.** `fallback` can run up to 24 route plans in one call (8
  directions x 3 lengths). It runs only after `unstick_target_tries` failed draws, which is rare
  outside pockets. #49 measures it with 60 fish and 100 items; #171 (the 100-item stress run) has
  to keep it bounded: one plan per fish per `neighbour_period_s`, or the candidates tried in
  distance order with the first routed one taken.
- **Main-area cruise levers, if the angelfish still misses 0.28 after D1.** Try them in this order:
  1. **Creep zone while routing.** `goal_blocked` stays true while a fish follows a route, so
     `creep_cap` uses the `item_creep_zone_factor` (3x) zone, about 27 cm for the angelfish. A fish
     with a route whose next waypoint is in sight has a way. Its creep uses the normal reach; the 3x
     zone stays for a fish with no route. This is the most likely cause of a low cruise near items.
  2. **Waypoint margin.** `item_route_margin_ratio` 0.1 puts the corners about 2.3 mm outside the
     brake line, so a fish on a corner-to-corner leg rides the stop line. Try 0.3 to 0.5 (7 to 11 mm
     for the angelfish). Keep each corner at the largest margin, up to that value, that is still
     outside the soft glass and every other grown footprint (else at margin 0), so narrow passages
     in the 17.8 cm medium tank stay open. A new value is a pinned tuning change; the owner may
     judge it at review.

### Implementation notes (Amendment 4, developer, after the review of 5b02e0b)

Built as in the notes above (D1, D2, `threads_gap`, climb slope). Deviations and findings:

- **`note_landed` takes the replaced set.** `set_obstacles` passes the set it replaces, and an item
  with the same shape in it is not recorded (an existing record of it is kept). With the rule as
  written (inside the footprint grown by the gated radius, at or above `top + r_v`), a fish braking
  at the stop line of an unchanged item sits a hair inside that grown footprint, was recorded when
  any other item changed, and then swam over the item (the 10-minute angelfish run, t = 32.7 s).
  An item that did not change did not land under the fish.
- **`FishSwimRoute.threads_gap` and `_crosses_gap` are removed.** `FishSwimItems._threads_gap` takes
  their place and shares `_open_pair` and `_passes_through` with `_open_gaps`. `route_off` is set
  and cleared in `seek_point` (and cleared when the route is dropped); the leg is limited to its own
  length. `FishSwimItems.is_over`, `is_deep` and `around_side` are private now (gdlint allows 20
  public methods); `needs_ease` and `descent_floor` are new public ones, `route_rest` too.
- **`is_deep` has no height condition** for an escaping fish (D1, "not recorded, in the grown ring").
- **Cruise levers.** Lever (i) (`creep_cap` uses the normal reach while the fish has a route) is in.
  Lever (ii) (a per-corner margin up to 0.4) was built and measured and is not in: no gain, and it
  would change a pinned value. 10-minute angelfish cruise at 1/60 s: 0.181 (D1 and D2 only), 0.198
  (with i), 0.193 (with i and ii); the no-item control is 0.472. None reaches 0.28.
- **Where the cruise goes (measured, not fixed).** Over the 10-minute angelfish run, 29 to 41
  percent of cruise steps had a speed below 0.01 m/s and 42 percent were braked to under a quarter
  of cruise speed by an item, with the fish at the stop line (clearance 0 to -1.2 mm, about the
  escape tolerance), its heading into the item and `item_speed` 0. Some fish stayed at one position
  for 80 s or more (`blocked_time` over 100 s) with the same fallback target: the stuck rule fires,
  but the new target is the same point. The test's frozen criterion does not see this (it counts
  only fish in the grown footprint of a changed item). A change to `brake_distance` for a fish at a
  corner (heading in along the nearest face, out along the other) made no difference. This needs a
  closer look at the wish at the stop line (`forces`) and at the fallback target, and is not a lever.

### Diagnosis of 3397143 and the fixes (architect, Amendment 4)

Date: 2026-12-02. Found with throw-away headless probes on the seeded 10-minute angelfish run
(1/60 s, layout and change script of `fish_item_runs.gd`). The probes read the `FishSwimMember`
fields at every step and tried each fix by replacing `FishSwimSim._items` with a subclass of
`FishSwimItems`. None of this is committed. The probe loop has no observer, so it gives 0.201
where the test gives 0.198. Variants that should be equivalent differ by about 0.02 to 0.03 on
one seeded run.

**Where the cruise goes.** Two of the four angelfish cruise about 340 s each with `blocked_time`
above 20 s, and nearly all slow cruise steps are theirs. Their goal is blocked (`goal_blocked`) and
they have no route. The stuck rule fires for them (20 and 27 times), but their stop-turn-creep cycle
resets `low_time` 87 to 117 times per fish first. When it fires, the new target is again one they
cannot reach. In a sample of those steps, `FishSwimRoute.plan` from the fish to its target succeeds
45 percent of the time: a route exists but the fish has none. The other 55 percent it finds nothing,
even without the ratio and node limits. `item_route_max_ratio` never decides: planning without it
changes no step of the run.

**Cause 1: a false escape skips the route (bug).** For an item the fish cannot pass over,
`refresh` sets `escaping` from the plan depth alone (Amendment 3, at every height), and then
`_refresh_route` returns early. Only after that does `refresh` look for the escape goal with
`FishSwimLimits.nearest_valid(..., clear = true)`. Its `FishSwimFree.nearest` and
`FishSwimObstacles.blocking` are 3D tests, so a fish above `top + r_v` of a low item that reaches
into its band counts as free there. The search returns the fish's own position and `escaping` is
reset to false. The fish ends with no escape, no route and a brake distance of 0 at the stop line.
The case here is the angelfish over the stones with top 0.09 m: it may not pass them, and its band
starts near 0.10 m. Most of the "route exists but the fish has none" steps are this case.

**Cause 2: the gap steering marks passages the brake does not let through.** `_open_pair` calls a
pair open when the Euclidean distance between the two footprints exceeds `2 r`. The brake stops at
the footprint grown as a square by `r` (`brake_distance`). The two agree for parallel faces. For
two corners, a passage with a Euclidean width between `2 r` and about `2.83 r` is marked open, so
`forces` exempts both items. But the square stop rects overlap, so the brake holds the fish at the
corner with its wish into the item, and no item term turns it away. That is 3 000 to 5 000 slow
steps per run ("marked item, corner, wish into it"). A fish that does get through such a place, or
through a gap just over `2 r x item_gate_ratio` that the route vertices (grown 10 percent more) do
not reach, is in an area the planner does not connect. Fish 0 at t = 55 s sits in a gap of 2.1 `r`
between two stones. The fixture flood fill puts its nearest free cell in a side area (label 5, not
the main area), and none of 46 sampled main-area cells has a route from it.

**Cause 3: the stuck rule picks again the point it gave up on.** `fallback` depends only on the
fish's position and its near items. When no candidate has a route it returns the plain point away
from the items, so a fish that has not moved gets the same unrouted point every 5 s.

**Tried and not to be built.**
- **The projection in `forces`.** It removes the into-item part of the wish in two steps: along the
  summed corner normal (`hold`), then along the summed face normal (`faces`). The second step can
  bring back an into-item part of the first. Fish 0 at t = 55 s: the school spacing wish
  (-13.5, 1.2) loses its part into one stone's face and then points into the other stone's corner.
  A correct cone projection (each normal on its own, applied last) lowered the cruise to 0.176, and
  to 0.153 together with the other fixes. With the fixes below the fish no longer waits there.
- **Planning a held target without `item_route_max_ratio`** made no difference.
- **Lever (ii) of the review notes** stays out.

#### Change list (developer)

1. **Escape before route** (`FishSwimItems.refresh`). The escape goal is found before
   `_refresh_route` runs. The special case: `nearest_valid(..., clear = true)` returns the fish's
   own position, but the plan depth still says the fish is deeper than the tolerance in the gated
   footprint of an item it cannot pass over (free only by height).
   - Then the escape goal is the point just outside that gated footprint. Take the deepest such
     item, cross its nearest face to `r x item_gate_ratio + _WIDTH_TOLERANCE_M`, clamp to the soft
     glass, and keep the fish's height.
   - `escaping` stays true and the fish swims there, braked only by the box (`_is_deep`).
   - Only when no item is deeper than the tolerance is `escaping` false, and then the route is
     planned in the same refresh.
   - `FishSwimFree.nearest`, `blocking` and the recovery ease stay as they are.
2. **One open-gap test with the brake** (`FishSwimItems._open_pair`, so also `_open_gaps` and
   `_threads_gap`). Keep the distance test. Add one more condition: a pair is open only when the
   two footprints, grown as squares by the stop radius `r` (the rect of `brake_distance`), do not
   overlap.
   - The test is a separating-axis test on the two oriented rectangles: four axes, and a gap of
     more than `_WIDTH_TOLERANCE_M` on one of them. Put it in a new pure method,
     `FishSwimObstacle.grown_apart(other, grow) -> bool`.
   - For parallel faces it gives the same answer as today (open above `2 r`, the #168 criterion),
     so the gap tests and the criterion do not change. For corners it marks only passages that the
     brake lets a fish through.
   - A version that grows by the gated radius gave the same runs.
3. **The stuck rule never picks the point it gives up** (`FishSwimSim._unstick` and
   `_pick_target`, `FishSwimItems.target_ok` and `fallback`). No stored state and no timer are
   added to the stuck rule: the failed point is `f.target` at the moment the rule fires.
   - `_unstick` passes `f.target` as `avoid` to `_pick_target` (not on the override path), and
     `_pick_target` passes it on to `target_ok` and `fallback`. A candidate within one body length
     (plan) of `avoid` is rejected.
   - After its 24 candidates and before the plain point, `fallback` tries the corners of the free
     space the fish can see:
     - **Corners:** the vertices `FishSwimRoute._vertices` gives with `from = to =` the fish and the
       `sight_mask`. Make it public as `vertices`. Make each one free with
       `nearest_valid(..., clear = true)`.
     - **A corner counts** when it is in sight (`segment_blocked` is false with the gate and the
       tolerance), is not near `avoid`, and is at least a quarter body length from the fish.
     - **Order:** corners at least one body length from the fish come first; ties go to the larger
       distance from `avoid`. The winner must pass `target_ok` without `min_distance`.
     - **Effect:** in a sealed pocket the fish moves calmly from corner to corner, which is the
       no-route case.
     - The plain point stays the last resort.
4. **A held target that has lost its route is replaced** (`FishSwimItems._refresh_route`, acted on
   in `FishSwimSim._refresh_neighbours`). This is rule 3 of Amendment 4 ("targets need a route")
   applied while a target is held, not only when it is picked. It is not a stuck-rule timer.
   - **When:** a cruising fish that is not overriding or escaping, whose goal is blocked, and for
     which `FishSwimRoute.plan` from its position finds no route.
   - **What:** it gets a new target through `_pick_target(f, body_length, f.target)` (item 3).
   - **How often:** at most once per `stuck_time_s` per fish. This needs one `FishSwimMember`
     field, `route_lost_at` (the simulation time of the last replacement), and no new tuning
     value. A spacing of 1 s cruised less (0.270).
   - **Wiring:** `FishSwimItems` sets a flag (`route_lost`) that the sim reads, because the items
     class cannot call `_pick_target`.

The override path (`free_hop`, the detour) does not change, and no tuning value changes. Items 1
to 4 run only while the world has items, so the no-item guarantee holds.

**Expected effect.** Ten-minute cruise at 1/60 s, probe loop, one seed (the bounds are 0.28 to
0.72):

| Variant | Angelfish | Neon tetra | Bronze corydoras |
| --- | --- | --- | --- |
| 3397143 as built | 0.201 | 0.404 | 0.430 |
| item 1 only | 0.266 | | |
| items 1 and 3 | 0.241 | | |
| items 1, 2 and 3 | 0.281 | | |
| items 1, 2 and 4 | 0.246 | | |
| items 1 to 4, as specified | 0.323 | 0.435 | 0.433 |

With items 1 to 4 no angelfish cruises with `blocked_time` above 20 s. The slow steps that remain
are turns in place at a stop line, or turns toward a target in sight. 0.323 is about two
run-to-run spreads above 0.28, so the tester's run of the real test decides.

**Tests (tester first) and pins.**
- **Unit tests:**
  - `grown_apart`: parallel faces at `2 r` plus and minus the tolerance, and two corners at 45
    degrees with a Euclidean gap of `2.5 r` (not apart).
  - `refresh`: a fish above `top + r_v` of a low item it cannot pass over, inside its gated ring,
    gets an escape goal outside that ring, or a route when it is free.
  - The stuck rule: two firings in a row never give targets within one body length of each other.
  - A fish in a hand-built sealed pocket gets corners in sight.
  - A cruising fish whose target loses its route (an item placed across the only way) gets a new
    target within one `neighbour_period_s`, and not again within `stuck_time_s`.
- **Pins to watch:**
  - `test_fish_items_pocket`: stuck-rule targets at least one body length away. The corner rule
    prefers one body length but accepts a quarter.
  - `test_fish_items_gaps` and `test_fish_items_three`: no change expected for parallel slabs.
  - The #35 suites: nothing runs without items.

#### The corydoras pitch flips (`test_fish_items_crossing`, 5 against 4)

D2 is not the cause: in the burst (fish 2, t = 465 s of the 10-item run) the fish has no record
(`landed_under` empty) and no descent floor. The route-length slope is not the cause either.

The fish is idle (mode 0, 0.002 m/s) beside an item, and `pitch_want` is
`atan2(want.y, |flat want|)`. In idle there is no seek wish, so the flat wish is only the item terms
of `forces` (push and go-round tangent). It falls from 0.6 to 0.03 within half a second while
`want.y` stays at about -0.05. The pitch wish therefore swings between about -0.08 rad and the
pitch limit, and the travel pitch rate changes sign five times in one second. In the no-item
control the idle flat wish is 0, so its pitch wish keeps one sign.

**Fix** (`FishSwimSim._update`, `FishSwimMember`). The item terms are horizontal ("Vertically it
changes nothing"), so they must not move the pitch either.
- Keep the wish from before `_items.forces` as `f.want_pre`.
- Smooth it exactly as `f.want` (same blend, same reset on a mode change), and fade it at the
  glass exactly as `want`.
- Compute `pitch_want = atan2(want.y, |flat(f.want_pre)|)`.

With no items `want_pre` equals `want`, so the #35 trajectories stay bit for bit the same, and the
room clamp and D2 do not change. The fix also keeps the pitch steady for a seeking fish whose flat
wish the stop line takes away. No probe measured it: the tester's crossing run is the check, with
the bound still `max(2, control)`.

#### Starts in a decorated tank (question from the BAs)

`FishView` builds the world with its obstacles before it adds the fish (`_rebuild` on a load or
`model_reset`, and `_on_fish_added`). The fish starts at `FishRestPose.compute`, which ignores items.
Then `add_fish` handles the items:
- **Centre in a box, or below `top + r_v` over an item it cannot pass over:** `needs_ease` starts
  `begin_recovery`.
- **Above such an item, inside its gated footprint:** `note_landed` records the item, and the fish
  swims off.
- **In the ring of such an item:** the escape of `refresh`, made reliable by item 1.

A start in a sealed pocket is not handled. The fish stays in the pocket under the stuck rule (with
item 3, calmly from corner to corner). That is the sealed-pocket behaviour of #171, but #171 does
not test starts. A start pose that avoids items is proposed as a separate issue.

#### Implementation notes of the fixes (developer, Amendment 4)

Items 1 to 5 are built as specified, with these deviations:
- **Item 1, brake while escaping.** Released as written, the escape of a fish that sits at its stop
  line (free only by height) let it dive 1 to 2 mm past the line at speed
  (`test_fish_items_drop`, 3 tests). `FishSwimItems._is_deep` therefore counts a fish as deep for the
  brake only when it is more than `item_tight_margin_m` past the tolerance. The escape goal and the
  skipped route are as specified. This lowered the angelfish cruise in the long run (0.14 on one
  seed): open, see the report.
- **Item 3, corners.** A corner counts only at one body length or more from the fish (not a quarter):
  `test_fish_items_pocket` (sealed pocket) asks for one body length. Ties go to the larger distance
  from `avoid`.
- **Item 5.** `FishSwimLimits.fade_at_glass` holds the glass fade (shared by `want` and `want_pre`),
  because `fish_swim_sim.gd` is at the 1000 line limit.

#### Review of 9906d9d and the second fix list (architect, Amendment 4)

Date: 2026-12-02. Measured without committing game code: a modified copy of
`fish_swim_items.gd` (and, for items 2 and 4 below, of `fish_swim_sim.gd`) replaced the original through
`take_over_path` before any script loaded it, so the real test files and the real run helper
(`FishItemRuns.run`, the metric of `test_fish_items_long`) ran on it unchanged. A copy of the
committed files gives the committed results exactly (angelfish 0.142 on the test seed). For the
spread, the same run was repeated with 8 more sim seeds (the `_rng` of the sim reseeded after the
fixture is built; same layout, same change script, same per-fish mean).

**Why the probe said 0.323 and the test says 0.142.**
- **Not the change list.** The 0.323 variant also planned without `item_route_max_ratio`, kept a
  list of failed targets for every pick with a `min_distance` (not only the one the stuck rule gave
  up), re-picked on every failed plan, and accepted corners at a quarter body length. Item 4 of the
  list said the ratio "never decides"; that variant still had it switched off.
- **No brake margin.** In the probe an escaping fish was braked only by the box from the first
  hair past the stop line. That is the dive that `test_fish_items_drop` rejects. The probe never ran
  the drop tests.
- **Another metric.** The probe pooled all cruise steps of the four fish; the test takes the mean
  of the four per-fish means.
- **One seed.** At 9906d9d the 8 other seeds give 0.086 to 0.150 (mean 0.117); the test seed (0.142)
  is one of the better ones. One 10-minute run has a spread (standard deviation) of about 0.02. A
  single probe number was never evidence of a margin over 0.28.

**What holds the fish at 9906d9d.** The CI run of 9906d9d has 13 failures: the angelfish long run,
the pocket with one exit of 1.5 x need (2), the item placed on a hovering fish with a second item
beside it (9, all species) and the closed gap of three items. The copy reproduces 12 of them in
the four short files. Four causes:
1. **The escape threshold is the stop line.** `refresh` sets `escaping` at a depth over the
   tolerance, which is where the brake stops a fish. `_is_deep` now asks for `item_tight_margin_m`
   more, so a fish between the two is escaping (no route, an escape goal 1.5 mm away) and still
   fully braked.
2. **The brake past the stop line is all or nothing.** Past the line, `brake_distance` returns 0 for
   any heading with the smallest part into the item. The fish then stands still unless its wish
   turns it, and often nothing does: the wish was cut to the face tangent and the glass fade, the
   push of a second item, or a face a few degrees off the heading puts a little of it back into the
   item. The placed-on case is this: the fish escapes along the closed channel, the push off the
   deep slab tilts its heading 0.09 rad into the other slab, whose stop line it is on, and its speed
   stays 0 for the rest of the 30 s.
3. **A marked open gap is braked as closed.** `speed_cap` calls `free_ahead` without
   `f.gap_marks`, so a marked item brakes at its full stop rectangle, while the doc of
   `_open_gaps` (and Amendment 1) says it brakes only for its box. In a gap a little over `2 r` the
   two stop rectangles leave the centre almost no room, so the fish stops at the corner with its wish
   into the item (the largest class of slow cruise steps in the long run, and the pocket and
   three-item failures).
4. **The line of sight from inside a grown footprint jumps at the tolerance.** Below it every leg
   counts as blocked (the start is inside the gated rectangle), above it the item does not count at
   all. This is wrong in both directions, but fixing it changed nothing measurable (below), so it
   is noted, not changed.

#### Second change list (developer)

1. **One threshold for "pressed in"** (`FishSwimItems.refresh`). A fish starts escaping from an
   item only when it is deeper than `tolerance + item_tight_margin_m`, the threshold `_is_deep`
   already uses. Between the stop line and that depth the fish is at its stop line: braked, with
   the line of sight and the route of any fish. Keep the developer's `_is_deep` margin.
2. **Glide along the stop line** (new `FishSwimItems.glide(world, f, pos, dx, dz) -> Vector2`,
   called in `FishSwimSim._update` right before `FishSwimLimits.glass_brake`, the result replacing
   `dir_x`, `dir_z`). This is the item version of the glass glide.
   - For each near item that is an obstacle at the fish's height and that it is neither deep in nor
     over (`_is_deep`, `_is_over`), take the stop rectangle of `brake_distance` (footprint grown by
     `gate - tolerance`).
   - **The fish is on a face** when it is inside the rectangle, or within `item_tight_margin_m`
     outside it across one face while inside the slab of the other axis. Inside, the face is the
     nearest one (the rule of `brake_distance`). At a corner (outside across both axes) nothing
     changes.
   - **The glide:** when the travel direction points into that face by a sine of at most
     `glass_glide_sin`, the part into the face is removed and the length is kept. Steeper headings
     are left alone, and the brake stops them as before.
   - **Why the drop tests hold:** the glide never adds a part into an item, so no fish goes deeper
     than the brake lets it. It only lets a fish on its line move along it. The glass keeps the last
     word: `glass_brake` runs after the glide, as today.
   - **Effects:** the velocity may differ from the heading by the same angle as at the glass, which
     the #35 head-first checks already allow. Nothing runs without items, so the #35 runs stay bit
     for bit the same. No new tuning value: glass and items glide by the same angle.
   - `fish_swim_sim.gd` is at the 1000-line limit; the call takes four lines, so move something
     small out (for example the glass-avoid block into `FishSwimLimits`).
3. **A marked gap item brakes for its box** (`FishSwimItems.speed_cap`). Pass `f.gap_marks` to
   `free_ahead` as `skip`, as `forces` already does for `blocked`. This is what the `_open_gaps` doc
   and Amendment 1 say. A fish that ends up deeper than the margin inside a marked item's stop zone
   escapes by rule 1. That is rare, and it is calm.
4. **The pitch wish of an idle fish** (`FishSwimSim._update`). With items 1 to 3 the fish folder
   has one more failure: in the corydoras 10-item run, fish 3 has 5 pitch-rate sign flips within
   1 s at t = 474.5 s, and the control has 4.
   - **The cause is not an item.** The fish is idle, no glide and no escape act, and
     `pitch_want = atan2(want.y, |flat(want_pre)|)`. The flat part of an idle wish is only the
     social push, which comes and goes, and `want.y` is a few hundredths. So the pitch wish swings
     between nearly flat and the pitch limit. This is the singularity of the no-item control too
     (4 flips, which is why that test's bound is `max(2, control)`). Changing the trajectories
     only moves where it shows.
   - **Fix:** while the fish is idle, the flat length used for the pitch gets
     `0.25 * wander_weight` added:
     `atan2(want.y, |flat(want_pre)| + (0.25 * wander_weight if mode is IDLE else 0))`.
   - **Effects:** cruise, dart, override and the recovery ease are unchanged. An idle fish still
     returns to its height, a little more slowly in pitch. This does change the no-item idle pitch.
     It is the one change here that is not limited to tanks with items, so the whole fish folder
     (including all #35 suites) and `tests/scenes/tank` and `tests/catalog` were run with it: no
     new failure.
   - **Tuning:** the sim takes no tuning literal (ADR 0015 rule 4), so the 0.25 becomes a new
     `FishSwimTuning` value, `idle_pitch_flat_floor` (0.25, a share of `wander_weight`), in the
     `.tres` too. The tuning-docs and catalog tests may list the fields; the tester adds it there.

**Tried and not to be built.**
- **Line of sight from inside** (cause 4): a leg from a start inside a grown footprint is blocked
  when it heads in across the nearest face (or, in a stricter form, unless it heads out).
  - The two forms gave the same runs as each other.
  - With items 1 to 3, 8 seeds: 0.229 against 0.212 without them. That is within the spread.
  - The short-test results were the same.
  - The discontinuity is real, but it is not what holds the fish, so it stays out of this round.
- **No escape from an item marked as an open gap:** it breaks both 1.25 x need amphora gap tests
  (slow over 6 s).
- **A pitch floor only near items** (instead of item 4): the floor switches on and off with the
  item list, and the neon tetra run had 11 flips in 1 s.
- **Items 1 to 4 of the first list** stay as built (with the developer's deviations, see below).

**Measured** (copies of the committed files with the items above; 10 minutes at 1/60 s, per-fish
mean as in the test; "8 seeds" is the mean and range over sim seeds 11 to 18):

| Variant | Tests run on the copy | Angelfish, test seed | Angelfish, 8 seeds |
| --- | --- | --- | --- |
| 9906d9d as committed | short files (pocket, gaps, three, drop): 12 failures, as CI | 0.142 | 0.117 (0.086 to 0.150) |
| + item 1 | short files: 18 failures | 0.179 | 0.152 (0.134 to 0.173) |
| + items 1 and 3 | short files: 11 failures | | |
| + items 1 to 3 | short files: 0 failures; fish folder: 2 failures (angelfish cruise, corydoras pitch flips 5 against 4) | 0.240 | 0.212 (0.141 to 0.261) |
| + items 1 to 4 (this list) | fish folder (171): 1 failure, angelfish cruise; `tests/scenes/tank` and `tests/catalog` (750): 0 | 0.214 | 0.223 (0.207 to 0.239) |
| items 1 to 3 with `item_creep_fraction` 1.0 (diagnosis only, 4 seeds) | | | 0.259 (0.248 to 0.281) |

With items 1 to 3 the neon tetra (0.427) and the bronze corydoras (0.403) stay inside the bounds.
Their long runs have no inside run, no clip, no swim-over, no frozen fish and no cap or
hard-limit break, and so does the angelfish run. The full suite outside these folders was not run
on the copy. Its other tests do not reach the fish steering, but the developer runs the full suite
on the real commit as required.

#### The angelfish cruise bound (for the code-reviewer and the BAs)

With every fix found, the 10-item angelfish run gives about 0.21 to 0.24 (seed spread 0.14 to
0.26). Without the creep slow-down near items it gives about 0.26. The no-item control is 0.472.
The run itself shows what is left:
- **Designed slow-downs:** the creep cap near items (25 percent of top speed at the radius) and the
  brake at each stop line.
- **Turns in place:** the angelfish turns at stop lines and at the glass, and it cannot swim over
  most items of this layout (Amendment 3).

None of these is a freeze; the frozen-fish, inside and slow-streak checks all pass. So 0.28 is not
reached by a fix of this design. It needs either a new steering feature (an earlier turn ahead of
items, route smoothing) or another acceptance bound. The bound is BA decision Q7 (the #35 balanced
bounds reused, widened by 20 percent).

Changing the bound is an acceptance-criteria decision. How briskly the fish move in a decorated tank
is also a look-and-feel question, so it goes to the owner (`needs:decision`) before anyone builds
toward a number.

The test method is a separate point (for the code-reviewer): one seeded 10-minute run has a spread
of about 0.02 to 0.03, so a bound near the expected value passes or fails on chance. Proposal:
- the mean over at least 4 sim seeds;
- or a relative bound against the no-item control of the same seeds, which removes most of the
  seed effect.

#### Implementation notes of the fixes: review (architect)

- **Brake margin in `_is_deep`:** keep. Item 1 extends it to the escape trigger, so both use one
  threshold.
- **Corners only at one body length:** keep. The sealed-pocket test asks for it, and the quarter
  body length of the first list was wrong.
- **`FishSwimLimits.fade_at_glass`:** keep (a pure helper with the same arithmetic).
- **Merged `_unstick` branches:** keep. The dart case resumes its mode and then picks with `avoid`
  as before. The override path is unchanged.

## Amendment 5: every catalog species, the merge with develop and the lost fixes (#168)

Date: 2026-12-09. Owner decision of 2026-12-09 on #168 ("make sure the new species does not break
the tests ... the tests cannot be weakened"), the BA decisions of the same day and the issue
sections "Catalog-wide avoidance" and "Merge with develop and the existing tests". No decided row
changes. No steering rule changes.

### Why

- develop gained 8 species (#179, #180). After the merge, the test table `FishApi.IDS`
  (`tests/helpers/fish_species_table.gd`) lists 11 species, and #181 adds 4 more.
- The #168 behaviour tests loop over `FishApi.IDS` in 30 places in 8 files. For the new ids, some
  loops would fail on a missing key (`COLUMN` of the fixed gap table, `FishItemRuns.GROUP_SIZE`).
  The others would run every reference case for every species and multiply the slow suites.
- The developer's fixes after the review of 9906d9d (the second change list above) were lost with
  the owner's disk. The code on the branch is 9906d9d. fd48ef6 changed only this file.

### Decision

1. **Explicit ratios for every catalog species.** `fish_swim_tuning.tres` holds an entry for each
   catalog species id in both `item_horizontal_radius_ratio_by_species` and
   `item_vertical_radius_ratio_by_species`. Entries equal to the defaults are written too, so a
   later change of a default does not move a species silently. The values come from the domain-BA
   table as amended on 2026-12-09.
   - `FishSwimTuning.horizontal_ratio_of` and `vertical_ratio_of` keep their fallback to
     `item_radius_ratio` and `item_vertical_radius_ratio`, so a species without an entry still
     swims. No shipped species relies on the fallback.
   - The script defaults in `fish_swim_tuning.gd` stay as they are. The resource is the data.
2. **The two rules are tests, not runtime checks.** Both live in
   `tests/catalog/test_fish_swim_item_tuning.gd`, against the `FishCatalog` loader:
   - every catalog id has an entry in both maps;
   - every key of both maps is a catalog id (no stale entry).
   A species and its two entries land in the same pull request. #181 adds its own four.
3. **Reference species and catalog-wide cases are separate.**
   - The behaviour tests written for the three reference species name them:
     `FishItemRig.REFERENCE_IDS`, in the order of the old `FishApi.IDS` (neon tetra, angelfish,
     bronze corydoras). They do not use the growing test table.
   - The catalog-wide cases enumerate the `FishCatalog` loader (`res://catalog/fish`), never
     `FishApi.IDS`, so a species added to the catalog is covered with no test edit.
   - Both kinds of case reuse one implementation of each check (the same rig primitives, constants
     and definitions). The catalog-wide set is lighter on purpose (issue body).
4. **The second change list stands as written** (items 1 to 4 above), with one addition. Item 4
   (the idle pitch floor) is the only change that also acts with no items. After the merge, the
   #35 suites of develop run every catalog species, so they are the check for item 4 on all 11
   species. If one of them fails because of item 4, that is an architect question, not a
   threshold change.
5. **Angelfish cruise bound.** The bound of the 10-item run follows the owner decision of
   2026-12-03 and the BA decision on it: angelfish mean 0.15 to 0.72, each fish 0.12 to 0.86;
   neon tetra and bronze corydoras unchanged. It is measured on the one test seed, as now. The
   bound's margin (about 28 percent under the lowest measured value) was set for one seed.

### Consequences

- The merge forces only species-list changes in the existing #168 tests, plus the angelfish bound
  from the owner decision. No other threshold, seed, tolerance or time limit changes.
- The catalog-wide cases add about 75 s on the CI runner (estimate from CI timings, plan
  addendum on #168). The 90 s budget of the issue stays.
- #181 and any later species batch: add the species file and its two entries. No #168 test is
  edited.

### Implementation note: the escape goal of a fish that has stopped (9810110)

Date: 2026-12-09. Code review round 1 of the Amendment 5 work. This is a steering change. The
decision above says "No steering rule changes", and item 4 says the second change list "stands as
written", so this note records the one deviation.

- **What.** `FishSwimItems._find_escape` keeps the stored escape goal only while the fish moves at
  `stuck_speed_m_s` or faster and is still within `item_escape_refresh_ratio x item_radius_m` of the
  point the goal was found from. Before 9810110 only the distance counted. A slower fish now finds
  its escape goal again, from where it is, on every refresh while it is escaping. `refresh` runs
  every `neighbour_period_s` (0.05 s), so the search runs at most 20 times a second per fish. It does
  not run every step.
- **Why.** The frozen-fish check caught an angelfish held 1 cm from an item for 10 s. Its escape
  goal was stale and lay across a box: the box braked the fish to a stop short of the goal, and
  because a stopped fish never left the refresh distance, the goal was never found again.
- **No new value.** The speed test reuses `FishSwimParams.stuck_speed_m_s` (`stuck_speed_fraction`
  x top speed), the threshold of the stuck rule. No tuning field is added. A fish that is not
  escaping, and any fish in a tank with no items, is unchanged.
- **Cost** (architect profile, 2026-12-09). The static 10-item run of the catalog suite was used:
  4 fish, 150 s at 1/60 s, the committed run helper, and an instrumented subclass of
  `FishSwimItems` injected into the sim in a scratch runner. No committed file was changed.

  | Species | Escape searches | Of these added by 9810110 | Time per search | Added time per run |
  | --- | --- | --- | --- | --- |
  | Discus | 5964 | 5776 | about 0.16 ms | about 0.9 s of about 25 s |
  | Kuhli loach | 180 | 96 | about 1.8 ms | about 0.2 s of about 21 s |
  | Bronze corydoras | 110 | 52 | about 1.5 ms | under 0.1 s of about 16 s |
  | Neon tetra | 0 | 0 | | 0 |

  The rule does not make the runs slower overall. With the escape rule from before 9810110, the
  same instrumented runs took about 30.6 s (discus), 21.4 s (kuhli loach) and 18.0 s (bronze
  corydoras), against about 25.0 s, 21.1 s and 15.9 s with it. The trajectories differ, and with
  stale goals the fish plan more routes. The slow catalog runs are slow because of the route
  planner and the open-gap pair tests (technical plan on #168, 2026-12-09). The escape search is
  not the cause.
- **For #49.** In a 60-fish tank the bound is one search per escaping, slow fish per 0.05 s
  refresh. A kuhli loach search costs up to about 1.8 ms. Keep this in mind when that issue
  measures the frame time.
- **Observation (not changed here).** In the static run, the discus is escaping in 55 percent of
  its fish-steps. In 88 percent of those it moves slower than `stuck_speed_m_s`. Almost all of those
  steps (17177 of 17327) are within a quarter body length of the escape goal. No centre enters a
  box, and the catalog suite does not check the discus for frozen fish. The developer or the
  tester should look at this when a discus check is added. It is not a finding of this review.
