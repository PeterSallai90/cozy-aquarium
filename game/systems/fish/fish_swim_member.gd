class_name FishSwimMember
extends RefCounted
## Everything FishSwimSim keeps about one fish (ADR 0015 rule 4); the public part is `state`.
## Internal to the simulation: nothing else reads or writes these fields.

var uid: String = ""
var params: FishSwimParams = null
var state: FishSwimState = FishSwimState.new()
var idx: int = -1
var position: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var yaw_rate: float = 0.0
var travel_pitch: float = 0.0
var speed: float = 0.0
var bias: float = 0.0
var mode: FishSwimState.Mode = FishSwimState.Mode.IDLE
var resume_mode: FishSwimState.Mode = FishSwimState.Mode.CRUISE
var mode_left: float = 0.0
var dart_timer: float = 0.0
var dart_left: float = 0.0
var dart_yaw: float = 0.0
var since_dart: float = 1.0e9
var target: Vector3 = Vector3.ZERO
var has_override: bool = false
var override_goal: Vector3 = Vector3.ZERO
var override_raw: Vector3 = Vector3.ZERO
var detour_left: float = 0.0
var last_sign: int = 0
var flip_clock: float = 0.0
var want: Vector3 = Vector3.ZERO
## The wish from before the item terms, smoothed and faded at the glass like `want`: the pitch
## follows it, because the item terms are horizontal.
var want_pre: Vector3 = Vector3.ZERO
var smooth_mode: FishSwimState.Mode = FishSwimState.Mode.IDLE
var low_time: float = 0.0
## Patience: grows while the fish is held back, shrinks half as fast while it moves.
var blocked_time: float = 0.0
## How far contacts pushed the fish in the current substep (all pushes together are limited).
var nudged: float = 0.0
## Where the fish was at the start of the current substep.
var step_from: Vector3 = Vector3.ZERO
var ahead_low: float = 0.0
var ahead_high: float = 0.0
var vert: FishSwimLimits.Vertical = FishSwimLimits.Vertical.new()
var anchor: Vector2 = Vector2.ZERO
var was_pinned: bool = false
var drift_left: float = 0.0
var drift_goal: Vector2 = Vector2.ZERO
var recovering: bool = false
var rec_from: Vector3 = Vector3.ZERO
var rec_to: Vector3 = Vector3.ZERO
var rec_dir: Vector3 = Vector3.ZERO
var rec_len: float = 0.0
var rec_total: float = 0.0
var rec_speed: float = 0.0
var rec_time: float = 0.0
## Placed items near the fish (indices into the world's obstacles) and for each whether the fish may
## pass over it (1) or must go round (0); refreshed with the neighbour search and on item changes.
var items: PackedInt32Array = PackedInt32Array()
var item_pass: PackedByteArray = PackedByteArray()
## True when the straight way to the goal of the fish is closed by a grown footprint.
var goal_blocked: bool = false
## The route round the items to `route_goal` (plan waypoints, the goal last) and the next
## waypoint (ADR 0016 Amendment 4). Empty when the goal is in sight.
var route: PackedVector2Array = PackedVector2Array()
var route_index: int = 0
var route_goal: Vector3 = Vector3.INF
## True when the route runs through an open gap: the gap steering takes the fish through it.
var route_off: bool = false
## Simulation time of the last target replaced because the held target had lost its route.
var route_lost_at: float = -1.0e9
## 1 for each near item that is one side of an open gap the fish heads for (item steering).
var gap_marks: PackedByteArray = PackedByteArray()
## True while the fish is deep inside the grown footprint of an item it cannot pass over (pressed
## into a gap, an item placed beside it): it swims to `escape_goal`, the nearest free point.
var escaping: bool = false
var escape_goal: Vector3 = Vector3.ZERO
## Where escape_goal was found from (it is searched again when the fish has moved on).
var escape_from: Vector3 = Vector3.INF
## True when the override target had to be moved out of the items (the arrival exemption of the
## stuck rule does not apply then).
var override_blocked: bool = false
## Items (uid) that landed under the fish while it hovered above them; the fish is free of them
## until it leaves their grown footprint (ADR 0016 Amendment 3).
var landed_under: Dictionary[String, bool] = {}
## The side (+1 or -1) a fish goes round an item by (item uid), and until when (simulation time).
var around_sign: Dictionary[String, int] = {}
var around_until: Dictionary[String, float] = {}
## The glass limits of the origin: hard (the clamp) and soft (what the steering keeps), x and z.
var hard: Vector2 = Vector2.ZERO
var soft: Vector2 = Vector2.ZERO
## Where braking stops a fish: between soft and hard.
var brake: Vector2 = Vector2.ZERO
