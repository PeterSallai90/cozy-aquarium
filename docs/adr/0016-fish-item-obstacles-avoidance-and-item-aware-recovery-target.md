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
