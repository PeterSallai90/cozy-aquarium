# Cozy Aquarium – Architecture, Setup & Delivery Guide

Oct 27, 2026 · @Peter Sallai

## Purpose and decisions so far

Cozy Aquarium is a free 3D PC game where players build and rebuild a home aquarium and stock it with fish, written entirely by AI under a human product owner. This document is the single reference for the architecture, the Windows 11 development setup, the GitHub board and CI/CD, and the first backlog. Mode 1 (cozy builder) is in scope; Mode 2 (simulation) is out of scope but the architecture prepares for it. Naming note: Mode 2 is called "simulation mode" in this guide, and "survival mode" refers to the same mode; the final name is decided later.

| # | Decision | Choice | Status |
| --- | --- | --- | --- |
| D1 | Game mode in scope | Mode 1 cozy builder; Mode 2 simulation later ("simulation mode" and "survival mode" both mean Mode 2; final name decided later) | Decided |
| D2 | Platform | PC: Windows primary, Linux and macOS builds as a bonus | Decided |
| D3 | Distribution | itch.io first, free, published only once the product owner is satisfied with the game's quality and experience; Steam optional later | Decided |
| D4 | Business goal | Free / hobby release | Decided |
| D5 | Visual style | Stylized, cozy, simple shapes with rich lighting | Decided |
| D6 | Engine and language | Godot 4.7.2 (pinned), statically typed GDScript, Forward+ renderer; environment set up with these tools | Decided |
| D7 | Camera | Front default view, orbit around and over, limited below the tank; photo mode may enter the tank, including through the glass | Decided |
| D8 | Text encoding | Unicode (UTF-8) everywhere; fonts must cover CJK and other non-Latin scripts | Decided |
| D9 | Languages | English default, Hungarian selectable; localization-ready from day one | Decided |
| D10 | Team | Human product owner and playtester; AI as BA partner, architect, developer, reviewer | Decided |
| D11 | Code hosting and board | GitHub on the owner's personal account (separate from the Claude account); GitHub Projects board | Decided |
| D12 | Development machine | Windows 11 x64 | Decided |
| D13 | Tanks | Three rectangular sizes in the MVP; more tank shapes added once the three rectangular tanks work | Decided |
| D14 | Progression | Mode 1 is a pure sandbox: everything unlocked from the start | Decided |
| D15 | Species | 15 real freshwater species | Decided |
| D16 | Fish interaction | Watching and feeding. No consequences in Mode 1, whether the player never feeds or overfeeds. Fish react to food when they notice it, not all at the same moment | Decided |
| D17 | Saving | Mode 1: autosave every five minutes by default, plus manual saves at any time; each save slot shows the last game screen. Mode 2 saving designed later. Photo mode is independent of saves; photos go to a "Cozy Aquarium" subfolder inside the player's Pictures folder, never directly into Pictures | Decided |
| D18 | Performance target | 60 fish and 100 decor items at 60 FPS on a mid-range PC | Decided |
| D19 | Repository visibility | Public: the free GitHub plan enforces branch rulesets only on public repositories, and public repositories get unlimited Actions minutes | Decided |
| D20 | Fish personality and names | Personality based on the species, plus an individual variation for every fish; every fish has a name, and the player chooses whether names are shown. Details later | Decided |
| D21 | Timeline | No target dates; milestones are done when they are ready | Decided |
| D22 | Versioning | MAJOR.MINOR.PATCH in game/version.cfg; PATCH rises with every pull request into develop and every owner playtest round; milestone M<n> is 0.<n>.0 (Release 1.0 is 1.0.0); tag vX.Y.Z on the main merge commit after the owner's merge; same scheme in all managed projects ([ADR 0017](adr/0017-game-version-file-patch-per-pull-request-and-version-checks.md)) | Decided |

All decisions are decided. A decision that changes later gets a new ADR in `docs/adr` and an updated row in this table. That folder is created with the repository skeleton (GitHub repository setup → Create the repository, backlog issue 2).

## AI team

You talk to one Claude Code session, the orchestrator; it runs specialist agents with fixed models, keeps the board and issues up to date itself, and calls you only for the decisions and gates you chose.

The team is built for the Claude Pro plan: Sonnet 5.6 by default, Opus only where it pays off and only if Claude Code offers it on the plan, one issue at a time. It is set up in Claude Code by backlog item B43 (see "Files that make up the team" below). The claude.ai project "Aquarium – BA" from the earlier plan is no longer used: the BA agents work inside the repository, so nothing is copied between chat windows.

### Roles

| Agent | Defined in | Model | Job |
| --- | --- | --- | --- |
| Orchestrator | The main Claude Code session; rules in the Orchestrator section of `CLAUDE.md` | Sonnet 5.6 | Your only conversation partner. Picks the next work from the board, runs the requirements and delivery flows, delegates to agents, sends you digests, escalates |
| Product BA | `.claude/agents/product-ba.md` | Sonnet 5.6 | Player value, cozy feel, scope, user stories, acceptance criteria |
| Domain BA | `.claude/agents/domain-ba.md` | Sonnet 5.6 | Aquarium realism, species data, Mode 2 impact |
| Requirements reviewer | `.claude/agents/requirements-reviewer.md` | Sonnet 5.6 | Challenges every story, asks questions, finds gaps and contradictions, runs the Definition of Ready |
| Architect | `.claude/agents/architect.md` | Opus 5.6 if available in Claude Code on the plan, otherwise Sonnet 5.6 | Technical plan per issue, ADRs, architecture drift checks |
| Tester | `.claude/agents/tester.md` | Sonnet 5.6 | Writes test cases from the acceptance criteria before coding starts, runs the suite, playtests through the Godot MCP server, writes the test report |
| Developer | `.claude/agents/developer.md` | Sonnet 5.6 | Implements the issue on a feature branch until all tests pass |
| Technical artist | `.claude/agents/technical-artist.md` | Opus 5.6 if available, otherwise Sonnet 5.6 | Blender assets, shaders, materials and lighting on a feature branch; renders previews and checks them against `docs/art-style.md` |
| Code reviewer | `.claude/agents/code-reviewer.md` | Opus 5.6 if available, otherwise Sonnet 5.6 | Independent review against the issue and `CLAUDE.md`; only its approval allows a pull request |
| Board keeper | `.claude/agents/board-keeper.md` | Haiku 5.5 | Issues, labels, fields, statuses, links between issues and pull requests |

Each agent file names its model with an alias (`sonnet`, `opus`, `haiku`), which Claude Code resolves to the current model. That is how model choice is automatic: the orchestrator picks the agent, and the agent file decides the model. The aliases `sonnet` and `opus` are used on purpose: when a new version comes out, the agents start it without a change to their files.

### Working with the orchestrator

- Open the Claude Desktop app → **Code** → Local → `C:\Dev\cozy-aquarium` and just say what you want: *"Continue with the board"*, *"Refine the feeding story"*, *"New idea: a day and night cycle in the room"*, *"I found a bug: …"*.
- From your phone, **Remote Control** lets you follow and answer the same session. The PC must stay on while the team works.
- The orchestrator reports when it starts an issue, when a pull request merges, a digest of decisions the BA agents made, and anything that needs you.

### Requirements flow

1. An idea or bug arrives: from you, from the tester, or from the backlog.
2. The product BA drafts the story; the domain BA adds realism and Mode 2 impact.
3. The requirements reviewer asks questions; the two BAs answer them. One review round, unless the reviewer finds a real gap.
4. Every answer is logged on the issue as a comment starting with "BA decision:", and the orchestrator sends you a short digest.
5. The reviewer runs the Definition of Ready; the board keeper moves the issue to **Ready**.

The BAs decide on their own unless a question hits one of these escalation triggers, in which case the issue gets the `needs:decision` label and you are notified:

- it contradicts a decided row in the decisions table;
- it changes scope (adds, drops or moves a feature between milestones);
- it is a look-and-feel judgment;
- it affects release or distribution;
- it is a naming decision (game, modes, species display names);
- the BAs cannot agree.

### Delivery flow

1. **Architect** writes the technical plan as an issue comment.
2. **Tester** writes the test cases from the acceptance criteria and commits them, failing, on the feature branch. Tests written before and apart from the code catch more mistakes.
3. **Developer** (or the **technical artist** for asset and render issues, first on mixed issues) implements until the tests pass, lint is clean and the build works. Long technical-artist work runs in stages with local handoff notes (see CLAUDE.md, Delivery step 4).
4. **Code reviewer** reviews the change. A rejection goes back to the implementer (developer or technical artist); after three rejected rounds the orchestrator escalates to you.
5. **Pull request into `develop`**, only after approval, with the test report attached. A hook enforces this: `gh pr create` is blocked unless the reviewer's approval record names the branch's current commit, so any change after the review needs a new review.
6. **CI and the owner gate** run; GitHub merges automatically when both are green.
7. **Board keeper** updates the issue and the board.

### Branches and gates

```
feature/<issue> ──PR──▶ develop ──release PR──▶ main
          auto-merge when CI and owner gate are green      you merge
```

| Pull request | Merged by | Requires |
| --- | --- | --- |
| Feature branch → `develop` | GitHub auto-merge, switched on by the agent | CI green; owner gate green |
| `develop` → `main` (release) | You | CI green; `owner-approved` label |

**Owner gate:** a required check that fails while a pull request has the `needs:owner` label without the `owner-approved` label. `needs:owner` is set in two ways:

- automatically by path rules, for changes to `CLAUDE.md`, `.claude/`, `.github/workflows/`, `.github/labeler.yml` (the path rules themselves), `game/project.godot`, `docs/adr/` (Godot version) and `docs/asset-licenses.md` (new assets);
- by the developer, technical artist or code reviewer for visible look-and-feel changes, which paths alone cannot detect.

Known limit: the labeler and the owner gate run on the `pull_request` event, so a pull request is checked by its own version of `owner-gate.yml`, `labeler.yml` and `.github/labeler.yml`. Those paths are gated themselves, and the code reviewer checks any change to them with extra care; review such pull requests closely before adding `owner-approved`. The same holds for `notify-owner.yml` on pull requests: it also runs on the `pull_request` event, from the pull request's own merge commit, so a change to it takes effect on that pull request itself, and a release pull request into `main` uses develop's copy. For issues it runs the copy on the default branch (`develop`), so a change there takes effect only after the merge. No notification is sent for pull requests from forks, nor while a pull request has a merge conflict (GitHub does not run `pull_request` workflows then; the gate has the same limit).

To let a gated pull request through, add the `owner-approved` label (GitHub does not let you approve pull requests that your own account opened, and the agents act as your account). Agents never add `owner-approved`, never merge into `main`, and never change rulesets; `CLAUDE.md` states this and the Claude Code permission settings deny it.

**Playable builds:** every merge into `develop` publishes a Windows build as a GitHub pre-release named `develop-latest`, replacing the previous one. Download it any time from the repository's **Releases** page.

### Notifications

- **In the session:** the orchestrator tells you directly.
- **On GitHub:** when `needs:decision` or `needs:owner` is added to an issue or pull request, a workflow posts a comment as the GitHub Actions bot that @mentions you, which reaches you by email and in the GitHub mobile app. A bot is needed because GitHub never notifies you about comments made by your own account, and the agents use your account. Labels the labeler adds come through the labeler (it calls `notify-owner.yml`), labels added by hand come through the `labeled` event of the issue or pull request, and each label add gives exactly one comment.

### Usage on the Pro plan

- Usage limits are shared between Claude chat and Claude Code; every agent and every chat draws from the same allowance.
- Sonnet 5.6 is the default. Opus 5.6 runs only for the architect, the technical artist and the code reviewer, and only if `/model` in Claude Code lists it.
- One issue at a time; no parallel development.
- The BA discussion runs as subagents in rounds, not as an agent team: agent teams run every teammate as a full session and are still experimental.
- If limits slow the team down too much, the Max plan is the lever: Opus by default for planning and review, and the BA group as a real agent team whose members message each other directly.

### Files that make up the team

The original set was created by backlog item B43 in one pull request, which was gated (`needs:owner`) because it changed `CLAUDE.md` and CI. Later issues added the technical artist (#110), the consultant agents and their guard (#135) and the night guard (#203):

| File | Purpose |
| --- | --- |
| `.claude/agents/*.md` | One file per agent: role, instructions, allowed tools, model. `consultant-security` and `consultant-analyst` are consultants that run only when you ask for them; they are not part of the delivery team |
| `.claude/settings.json` | Default model for the main session, permission allow and deny rules, hook registration |
| `.claude/hooks/require_review.py` | Blocks `gh pr create` without a current review approval, and `gh pr merge` of a pull request into `main` |
| `.claude/hooks/consultant_guard.py` | Keeps the consultant agents read-only outside their own notes folder; registered in the two consultant agent files, not in `.claude/settings.json` |
| `.claude/hooks/night_guard.py` | Reminds you and the agents of the PC shutdown on a night before a work day; it only reminds and never blocks |
| `CLAUDE.md`, Orchestrator section | Flows, escalation triggers, digest format, one-issue-at-a-time rule |
| `.github/labeler.yml` and `.github/workflows/labeler.yml` | Path rules that add `needs:owner` |
| `.github/workflows/owner-gate.yml` | The owner gate check |
| `.github/workflows/notify-owner.yml` | Bot comment that notifies you |
| `.github/workflows/prerelease.yml` | `develop-latest` Windows pre-release |

`.claude/state/`, where the review approval record, previews and stage handoff notes live, is ignored by Git.

## Technology stack

Godot 4 with statically typed GDScript is the core choice, because every part of a Godot project (scripts, scenes, materials, UI layouts) is plain text that an AI agent can read, change and test without a human clicking in an editor.

| Area | Choice | Why |
| --- | --- | --- |
| Engine | Godot 4.7.2 (pinned at project start), standard build, not .NET | Free (MIT), text-based scenes, headless test and export, no license activation in CI |
| Language | GDScript with static typing enforced | Best engine integration, fast iteration; typing gives the AI compile-time feedback |
| Renderer | Forward+ | Best water, glow, volumetric fog and light quality; acceptable because the target is PC only |
| Tests | GdUnit4 (unit and scene tests) | Runs headless in CI; supports scene runners for input and camera tests |
| Lint and format | gdtoolkit 4 (`gdlint`, `gdformat`) | Consistent style regardless of which model wrote the code |
| 3D content | Blender 5.2, driven by Python scripts; CC0 asset packs | Stylized assets can be generated and versioned as code |
| Code editor | VS Code with the godot-tools extension | For you to read code and diffs; the AI edits files directly |
| AI coding agent | Claude Code | Works in the repository, runs Godot, tests and Git itself |
| Version control | Git with Git LFS, GitHub (personal account) | Issues, board, pull requests and CI in one place |
| CI/CD | GitHub Actions | Lint, test, build Windows/Linux/macOS, publish to itch.io |
| Distribution | itch.io via `butler` | Free hosting, automatic patch uploads, no review process |
| Translations | gettext `.po` files | Standard format; editable in Poedit by a human translator if ever needed |

Unity with C# was the main alternative. It has more ready-made assets and more C# training data, but much of its work happens in the editor GUI, CI needs license activation, and its licensing terms have changed repeatedly. For a free, AI-built, PC-only, stylized game, Godot carries less risk.

## Game architecture

The aquarium is data, and the 3D scene is only a view of that data: every system reads and changes one serializable model, so saving, undo, testing and the future simulation mode all work on the same object.

### Layers

1. **Catalog** – read-only definitions of every species, plant, substrate, decoration and tank. Stored as typed Godot resources (`.tres`, plain text).
2. **Aquarium model** – the current state: chosen tank, substrate and colour, placed items with transforms, fish instances. Pure data, no nodes, serializable to JSON.
3. **Commands** – every change to the model (place, move, rotate, recolour, delete, add fish) is a command object with `do()` and `undo()`. This gives unlimited undo/redo and a single place to validate changes.
4. **Systems** – placement, fish behaviour, feeding, camera, photo mode, save/load, settings and localization. Systems listen to model change signals, which the model emits itself, and to the `EventBus` autoload (`game/systems/event_bus.gd`, a Node), which re-emits the command history's signals, carries `language_changed(language)` from the `Localization` autoload, `setting_changed(section, key, value)` from the `Settings` autoload (ADR 0003) and `tank_displayed(tank_id)` from the room after it swapped the tank (empty id: no tank shown), `item_picked(catalog_id)` and `item_pick_cleared` from the item browser (#30), `item_pick_clear_requested` from placement (the browser answers with `clear_pick()`), `item_delete_requested` and `item_colour_requested(has_colour, colour)` from the HUD (placement answers by running the command, #32), `item_selected(uid)` and `item_selection_cleared` from the placement system, the only owner of the selection (#31, ADR 0012), `aquarium_opened` from the save session after another aquarium was loaded (the room shows the default front view, #214, ADR 0018), and `fish_pause_requested(paused)`, `fish_override_requested(uid, target)` and `fish_override_cleared(uid)` for the fish behaviour seams that #46 and #37 emit and `FishView` forwards to the steering model (#35, ADR 0015); they never talk to each other directly. The model never references `EventBus`.
5. **Presentation** – scenes, shaders, UI and audio that render the model.
6. **Game mode** – `CozyMode` now. `SimulationMode` later adds a fixed-rate simulation tick and rules on top of the same model and catalog.

### Catalog schema (Mode 2 ready)

Every species carries its simulation attributes from day one. Mode 1 ignores them, with one exception: placement validity reads the real size `footprint_cm` of an item (width, height, depth; #33, ADR 0012 Amendment 2), which keeps its Mode 2 meaning and is never tuned for placement; the AI BA fills them with real data as species are added, so Mode 2 starts with a complete catalog.

```gdscript
class_name FishSpecies
extends Resource

# Enum values are only appended, never renumbered; UNSET = 0 so a filled field never equals the
# empty default (#34, ADR 0013).
enum Zone { UNSET = 0, TOP = 1, MIDDLE = 2, BOTTOM = 3 }
enum Temperament { UNSET = 0, PEACEFUL = 1, SEMI_AGGRESSIVE = 2, AGGRESSIVE = 3 }
enum Light { UNSET = 0, LOW = 1, MODERATE = 2, HIGH = 3 }

# --- Mode 1: identity and presentation ---
@export var id: StringName = &""            # "neon_tetra"; frozen once a save can contain it
@export var name_key: String = ""           # translation key "fish.neon_tetra.name"
@export var description_key: String = ""    # "fish.neon_tetra.description"
@export var scientific_name: String = ""    # Latin binomial; data, never a key, never in .po/.pot
@export var scene: PackedScene = null       # wrapper scene with the species ShaderMaterial (ADR 0013)
# Append-only: a saved fish stores `variant` as an index into this list. Never remove, reorder or
# change an entry; the snapshot test (game/tests/data/colour_variants_frozen.json) fails otherwise.
@export var colour_variants: Array[Color] = []
@export var adult_length_cm: float = 0.0    # standard length (snout to tail base), drives the scale
@export var preferred_zone: Zone = Zone.UNSET
@export var schooling: bool = false
@export var swim_speed: float = 0.0          # relative, 1.0 = a medium mid-water fish
# Mode 1 behaviour (#35, ADR 0015): inputs of the steering model, never dropped or renamed.
enum GroupStyle { UNSET = 0, SOLITARY = 1, TIGHT_SCHOOL = 2, LOOSE_GROUP = 3, FORAGING_GROUP = 4 }
@export var group_style: GroupStyle = GroupStyle.UNSET  # schooling == TIGHT_SCHOOL or FORAGING_GROUP
@export var idle_share: float = 0.0          # species mean share of time spent idle, 0..1
@export var dart_interval_min_s: float = 0.0
@export var dart_interval_max_s: float = 0.0
@export var dart_duration_min_s: float = 0.0
@export var dart_duration_max_s: float = 0.0
@export var turn_rate_max_deg_s: float = 0.0
@export var pitch_limit_deg: float = 0.0
@export var nose_down_bias_deg: float = 0.0  # body pitch while foraging; 0 = none

# --- Mode 2: simulation (stored now, used later) ---
@export var temp_min_c: float = 0.0
@export var temp_max_c: float = 0.0
@export var ph_min: float = 0.0
@export var ph_max: float = 0.0
@export var min_group_size: int = 0
@export var min_tank_litres: int = 0
@export var bioload: float = 0.0             # waste production, relative design scale
@export var temperament: Temperament = Temperament.UNSET
@export var diet: Array[StringName] = []     # "flakes", "pellets", "sinking_pellets", "live", ...
@export var light_preference: Light = Light.UNSET
@export var needs_hiding_places: bool = false
@export var incompatible_with: Array[StringName] = []
```

Plants, decorations, substrates and tanks follow the same pattern: presentation fields plus simulation fields such as light need, growth rate, effect on water parameters, or volume in litres. These schema scripts live in `game/catalog/`, which exists only after the repository skeleton (GitHub repository setup → Create the repository, backlog issue 2); the fish schema itself is written in backlog issue 23.

### Aquarium model and save format

The sample is shown compact; the game writes the same keys in the same order, indented with two spaces (see Encoding below).

```json
{
  "format_version": 1,
  "name": "My first tank",
  "tank_id": "tank_medium_1",
  "substrate": {
    "id": "sand_fine",
    "colour": "#E8D9B0",
    "heightmap": { "size": [3, 2], "data": "AAAAAAAAAD8AAIA/AACAPgAAAD4AAIA9" }
  },
  "items": [
    { "uid": "a1f3c07e", "catalog_id": "rock_slate_01", "position": [0.1, 0.0, -0.05],
      "rotation_y": 35.0, "scale": 1.0, "colour": null },
    { "uid": "5b2e9d14", "catalog_id": "driftwood_02", "position": [-0.2, 0.0, 0.03],
      "rotation_y": -90.0, "scale": 0.8, "colour": "#7A5C3E" }
  ],
  "fish": [
    { "uid": "f0019a3c", "species_id": "neon_tetra", "variant": 0, "nickname": "" }
  ],
  "created": "2026-10-27T18:00:00Z",
  "modified": "2026-10-27T18:30:00Z"
}
```

Rules:

- **Versioning.** `format_version` increases with every change to the file shape that an older build would misread or lose on re-save, additive optional keys and blocks included, with no pre-release exception. Each increase adds exactly one migration step (from version N to N+1), which may be empty when old files need no change. Never change the meaning, unit or type of an existing key without a bump and a migration step. A build refuses a file with a newer `format_version` and never rewrites it. Unknown keys are ignored on load and dropped on save, so an optional key or block that does not bump the version is not allowed: an older build would silently drop it on re-save.
- **Optional blocks for later data (Mode 2).** New data, including all Mode 2 data, is added only as new optional keys or blocks with defaults, never by changing a v1 key, so a file without them loads with defaults and every Mode 1 save is a valid Mode 2 starting point. Per-fish and per-item data goes into a separate block keyed by the `uid`, never into extra fields of the `fish` or `items` entries and never keyed by list index or species; an entry whose uid has no fish or item is orphaned and ignored, and a fish or item with no entry gets default state. Every such block comes with a version bump (rule above).
- **Contents.** The file stores the Mode 1 model only, with ids for catalog data (`tank_id`, `substrate.id`, `catalog_id`, `species_id`, `variant` as an index into the species `colour_variants`). It never stores catalog values (litres, sizes, species needs, Mode 2 fields), the undo history, derived values such as personality, a mode field, camera or UI state, settings or photos. Units: metres (tank-local), an item's `position.y` in metres above the substrate surface at its (x, z) (ADR 0011), degrees for `rotation_y`, unitless `scale`, heightmap values in metres above the tank floor, UTC timestamps `YYYY-MM-DDTHH:MM:SSZ`.
- **Fish names.** A fish stores an empty `nickname` until the player types one. The shown name is the nickname, or, when it is empty, the translation of a key derived from the uid by `FishDefaultName` (salt `fish.name.default`, 30 keys `fish.default_name.01` to `.30`); the list is frozen at the owner approval or the v0.1 tag, and a later change needs a `format_version` bump whose migration writes the old derived name into `nickname` ([ADR 0014](adr/0014-derived-default-fish-name-and-fish-commands.md)).
- **Name rules.** Every name a player types (fish `nickname`, aquarium `name`, #69; save labels, #242; later the new-aquarium name) follows one set of rules, kept only in `NameRules` (`game/model/name_rules.gd`, pure and static): line breaks and tabs become spaces, other control characters are removed, Unicode spaces at the ends are trimmed, at most 40 code points without cutting a visible character, and a text with nothing visible is empty, which shows the default name. The rules apply when a player confirms a name; the model, the codec and a load never clean or cut one. Visible characters come from `TextServer.string_get_character_breaks()`, whose Unicode data an exported build has only with `internationalization/locale/include_text_server_data=true` in `game/project.godot` (about 4.6 MiB): without it every code point counts as a character, in the exported game only. A test pins the setting. The typing and paste limit is in `NameField` and the rename control in `NameEditor` (`game/ui/naming/`), never `LineEdit.max_length`, which cuts a text set by code.
- **Encoding.** UTF-8 without a byte order mark (one leading BOM is accepted on load, never written), LF line endings, two-space indentation, one trailing newline, keys in the order of the sample, items and fish in list order. Numbers are plain JSON numbers: floats in a short text that reads back to the same 64-bit value (for example `35.0`, `0.1`, `1e-07`; `-0.0` keeps its sign), integers without a decimal point. Strings escape `"` and `\`, use `\b \t \n \f \r` for those characters and `\u00XX` (uppercase hex) for every other character from U+0000 to U+001F, and write everything else, including `/` and non-ASCII, as raw UTF-8, so the file never contains a raw control byte or `\v`. Colours are uppercase `#RRGGBB` when alpha rounds to 255, otherwise `#RRGGBBAA`; components are clamped to 0..1 and stored at 8 bits per channel; only an item `colour` may be `null` (no colour). The heightmap is `{ "size": [W, H], "data": "<base64>" }`, where `data` is W×H raw IEEE-754 float32 values, little-endian, row after row; a flat heightmap is `{ "size": [0, 0], "data": "" }`.
- **Validation.** A load is all or nothing: the file is decoded into a fresh model, and only a fully valid one replaces the live model. Uids are exactly 8 lowercase hex characters and unique across items and fish; `uid`, `catalog_id` and `species_id` are required; any other missing key gets its default; a present key with the wrong type, including `null`, makes the file damaged. The reader follows RFC 8259 strictly: a trailing comma, a raw control character or invalid escape in a string, a lone surrogate, `NaN` or text after the top-level value make the file damaged, and a duplicate key keeps its last value. Limits: file size 16 MiB, nesting 64 levels (later formats must stay within it), heightmap side 1024, `variant` 0 to 255. The writer applies the same rules to the model and refuses to write a file the reader would refuse.
- **Files.** The save store writes only below `user://` (no `..` segment, not ending in `/`) and replaces a file safely: it writes `<target>.tmp` in the same folder, checks its length, then renames it over the target. Result kinds: OK, not found or unreadable, damaged, newer version, path refused, write failed, internal.
- **Slots, autosave and thumbnails.** The game autosaves every five minutes by default while there are unsaved changes, and the player can save to a named slot at any time; each slot shows a thumbnail of the last game screen (D17). Manual slots (#214, [ADR 0018](adr/0018-save-slot-files-own-slot-and-unsaved-state.md)) are the `*.json` files of `user://saves/`, named `slot_<8 hex>.json`; the open aquarium's own slot and its unsaved state (judged by content) are held by `AquariumSession` and not saved. Save writes to the own slot; without one, and for Save as…, the player chooses a new save or an existing one in the slot picker, and another save is replaced only after a question (#241, ADR 0018 Amendment 2). A manual save can have a label, a name of its own apart from the aquarium name: it is stored in the small file `<name>.label` next to the save, never in the save JSON, so renaming a save changes neither its content nor its date (#242, ADR 0018 Amendment 3). The autosave (#215, [ADR 0019](adr/0019-autosave-file-link-worker-thread-and-life-cycle.md)) is `user://saves/autosave.json`; it exists only while it holds work that is in no manual slot, it is written on a worker thread, and the small file `autosave.link` next to it remembers its manual slot. The picture of a slot (#227, ADR 0018 Amendment 4) is `<name>.png` next to the save, never in the save JSON: the aquarium from the current camera angle without the UI, the placement ghost, the selection glow and the fish name labels. It is tied to the bytes of its save by a hash, so an old picture is never shown for a new save; without a fitting picture the slot shows a placeholder. Saving for Mode 2 is designed later. Photo mode pictures are not part of saves (see Camera specification).
- **Where the code lives.** The model is backlog issue 5 and the serializer backlog issue 6. The serializer is split in two: the pure codec in `game/model` (`SaveCodec`, `SaveResult`, `SaveMigrations`, `SaveRules`: text to model and back, versioning, migrations and validation, with no file access and no clock; `SaveJson` and `DecimalDouble`: the codec's own JSON writer and strict RFC 8259 reader, nesting limit 64, with correctly rounded decimal-to-double conversion, because Godot's `JSON` and `String.to_float` misread about one in ten 16–17 digit decimals and `JSON.stringify` writes invalid control-character escapes) and the file I/O in `game/systems/save_store.gd` (`SaveStore`: save path policy, safe write, clock, and the load entry point that refills the live model and clears the undo history).

Model conventions (issue #16): positions are metres in tank-local space (+Y up, +X to the right from the front view, +Z toward the front glass, origin at the centre of the inner tank floor); an item's `position.y` is its height above the substrate surface at its (x, z), 0 meaning resting on the substrate, so a substrate change never moves an item in the model (H1, the surface comes from `SubstrateSurface`, ADR 0011); `rotation_y` is in degrees; `scale` is a uniform factor; an item without a colour has `has_colour = false` and is saved as `"colour": null`; uids are 8 lowercase hex characters shared by items and fish; the heightmap is a `PackedFloat32Array` of heights in metres above the tank floor plus its size, empty meaning flat at the fill depth of the substrate type (ADR 0011). Commands never change `created` or `modified`; save and load set them through `AquariumModel.set_save_times()`, which only the save code calls (enforced by a test scan). The undo history is session-only and never saved.

### Core systems

| System | Responsibility | Key technique |
| --- | --- | --- |
| Placement | Pick, place, move, rotate, delete items inside the tank | Ghost preview; the pointer ray meets the plane of the nominal substrate surface from `SubstrateSurface`, item y above it (ADR 0011); free position, rotation in 15° steps with a 1° Shift fine step; selection by an analytic hit test of item bounds, no physics; validity through `PlacementRules`: the oriented footprint rectangle from `footprint_cm` lies inside the interior, overlaps no other item (touching allowed, 0.1 mm tolerance) and stays under the interior height and, for rocks and ornaments, under the water line, measured from the floor with the surface at the item origin; a refused rotation of the selected item returns to its model angle and a refused drag drop is cancelled, each with a short coral pulse of the selection glow on the item (ADR 0012 Amendment 2); one command per place, drop, rotate hold, delete or recolour; delete and recolour are asked through `EventBus.item_delete_requested` and `item_colour_requested`, and the tint of a colourable item is a per-instance shader parameter on shared meshes and materials ([ADR 0012](adr/0012-placement-system-drawn-items-hit-test-and-validity-seam.md)) |
| Substrate | Five substrate types from the catalog, colour from a short swatch list, sculpting slopes (#29) | 3D bed: settled baked stones, dark core, ray-cast sand, assembled on a worker thread, flat at the fill depth of the type until #29 ([ADR 0011](adr/0011-substrate-bed-surface-height-and-grain-instancing.md)); colour as a shader parameter on the bed's material copies; defaults and load fallback: ADR 0010 |
| Fish behaviour | Natural movement within the tank | Boids (separation, alignment, cohesion) by `group_style`, preferred depth zone, obstacle avoidance (placed items: #168), idle and dart states; species personality with individual variation per fish (D20), derived from the uid by `FishPersonality` (`game/model`, frozen salts `fish.trait.*`, never saved). A pure steering model `FishSwimSim` (`game/systems/fish/`, no Node references, injected delta and random source, fixed substeps) takes every tuning value as input: species behaviour fields of `FishSpecies` and the global `FishSwimTuning` resource (`game/catalog/behaviour/fish_swim_tuning.tres`); one recovery ease for fish outside their limits, one stuck rule, a `paused` flag and an override target fed through `EventBus` ([ADR 0015](adr/0015-fish-swimming-steering-model-tuning-inputs-and-per-frame-driver.md)); placed items reach the model as plain obstacle boxes in `FishSwimWorld`, solid for fish, and the one recovery target search is item-aware ([ADR 0016](adr/0016-fish-item-obstacles-avoidance-and-item-aware-recovery-target.md)) |
| Fish animation | Swimming without rigs | Vertex shader: sine-wave body bend scaled by speed (`game/shaders/fish.gdshader`, one material per species, per-fish instance parameters; the tail phase is advanced on the CPU, ADR 0013 Amendment 1); `FishView` (`game/scenes/tank/fish/`) draws one node per fish, starting at a resting pose derived from the uid, never saved, with the swim bottom from `SubstrateSurface` through `FishZones` ([ADR 0013](adr/0013-fish-presentation-mask-layout-shader-contract-and-derived-resting-pose.md)), and steps the steering model every frame while it has fish and a tank, then emits `poses_moved` (ADR 0015). Name labels (#164): `FishLabelView` (`game/scenes/tank/fish/fish_label_view.gd`), a sibling of `FishView` in the tank frame and part of the fish presentation, shows one upright `Label3D` per drawn fish at pose position + scaled `above_m` + 0.02 m while the `[fish] show_names` setting is on; it reads `FishView` only through its read-only queries and its `refreshed` and `poses_moved` signals (the latter connected only while labels are shown, so labels follow moving fish in the same frame), and has no `_process` |
| Feeding | Drop food; fish notice and eat it gradually, not all at once; no hunger or overfeeding consequences in Mode 1 | Particle food with simple physics; each fish notices food after its own short random delay, then switches to a seek state |
| Camera | Orbit, zoom, limits, photo mode | See the camera specification; world input routing and modal blocking: [ADR 0008 (Amendments 1 and 2)](adr/0008-world-input-routing-and-modal-blocking.md); build camera collision: [ADR 0009](adr/0009-build-camera-collision-analytic-solids.md) |
| Water rendering | Cozy, readable water | Glass shader; water surface; in-tank fog as a `FogVolume` bounded to the water, with all fog values in one `WaterFogSettings` resource; depth tint scaled by path length; caustics from the lamp onto the surfaces inside the water, with the caustic values in one `WaterCausticSettings` resource; bubbles. Water volume contract, fog quality hook and caustics (Amendment 1): [ADR 0007](adr/0007-water-volume-contract-and-fog-quality-hook.md) |
| Save/load | Save format, validation and migration (issue 6); slots, autosave and thumbnails (issue 27) | Pure `SaveCodec` in `game/model`; file I/O and safe write in `SaveStore` (`game/systems/save_store.gd`); the load replaces an empty or unknown substrate id with the default before the model is refilled, with one warning and no history entry (ADR 0010); slots as files through `SaveSlots`, their labels through `SaveLabels`, their pictures through `SavePictures` (taken by `PictureTaker` in `game/systems/camera/`), the own slot and the unsaved state in `AquariumSession` (`game/systems/saves/`), the five-minute timer in `Autosaver` and the worker-thread write in `AutosaveJob` (ADR 0019), the in-game menu in `game/ui/menu/` and the slot list, slot picker and dialogs in `game/ui/saves/` (ADR 0018) |
| Settings | Language (issue 7); audio, graphics quality, controls (issue 9) | One Godot `ConfigFile`, `user://settings.cfg`, written only through `SettingsStore` (`game/systems/settings_store.gd`): one section per area (`[general]` holds `language`; `[fish]` holds `show_names`, bool, default false, the fish name labels of #164; issue 9 adds `[audio]`, `[graphics]`, `[controls]`), the file is read again right before each write so unknown sections and keys survive, it is replaced safely (`.tmp` plus rename), a file that does not parse is copied to `settings.cfg.bak` on the next write, and the game never writes it at startup. Every setting except the language is a typed `SettingKey` (section, key, type, default, optional range; wrong type gives the default, out of range is clamped) read and written through the `Settings` autoload (`game/systems/settings/`), which emits `EventBus.setting_changed` once per real change and reports a failed write through `get_last_save_error()`. The settings screen (`game/ui/settings/`) builds its sections from `settings_sections.tres`; see ADR 0003 |
| Localization | All visible text; the current language | gettext `.po`, `tr()`/`tr_n()` keys only; the `Localization` autoload (`game/systems/localization/`, registered after `EventBus`) owns the language API and emits `EventBus.language_changed` |

### Repository layout

The repository skeleton has been created (GitHub repository setup → Create the repository, backlog issue 2). The tree below is the target layout written at skeleton time and is not kept in sync with the repository; the folders and files in the repository take precedence over it. Every file, and the step that creates it, is listed in "Repository files and when they are created".

```
cozy-aquarium/
├─ game/                     # the Godot project (project.godot lives here)
│  ├─ catalog/               # .tres definitions: fish/, plants/, decor/, substrates/, tanks/
│  ├─ model/                 # aquarium model, commands, command history, save codec (no Node scripts, no file I/O)
│  ├─ systems/               # EventBus, Localization (localization/) and Settings (settings/) autoloads, save store, save slots (saves/), settings store, placement, fish, camera, photo
│  ├─ scenes/                # main menu, build scene, tank, furniture
│  ├─ shaders/               # water, glass, caustics, swim, sway, substrate
│  ├─ ui/                    # themes, screens (settings screen in ui/settings/, item browser in ui/catalog/, fish panel in ui/fish/, name field and rename control in ui/naming/, in-game menu in ui/menu/, save list and dialogs in ui/saves/), font layer helper, glyph test scene (ui/dev/)
│  ├─ assets/                # models (.glb), textures, audio, fonts — tracked with Git LFS
│  ├─ localization/          # messages.pot (generated), en.po, hu.po, extra_keys.txt
│  └─ tests/                 # GdUnit4 tests mirroring the folders above
├─ tools/
│  ├─ blender/               # Python scripts that generate stylized assets
│  └─ scripts/               # helper scripts; the table in "Every file and folder" lists them
├─ docs/
│  ├─ adr/                   # architecture decision records
│  ├─ art-style.md
│  ├─ vision.md
│  ├─ glossary.md
│  └─ asset-licenses.md
├─ .github/                  # workflows, issue templates, PR template
├─ CLAUDE.md
├─ .gitattributes
├─ .gitignore
├─ .editorconfig
└─ README.md
```

## Camera specification

The build camera behaves like a person walking around a real tank on a cabinet: it orbits freely around and over the tank but cannot drop below the cabinet; only photo mode may enter the water. All numbers below are starting values, tuned during playtesting and kept in one settings resource.

### Build camera (orbit)

| Parameter | Starting value | Notes |
| --- | --- | --- |
| Pivot | Centre of the tank's water volume | Panned in the screen plane, clamped per axis to the interior footprint (x, z) and the water height (tank floor to water line), never outside it |
| Default view | Front, elevation 5°, tank width fills about 85% of the screen | Restored by the reset action; 85% up to 16:9, wider screens keep the 16:9 framing ([ADR 0005](adr/0005-camera-fov-reference-and-default-framing.md)); a tank too tall for 85% (the small tank, about 77% at 16:9) is framed so that the tank, its trim and the cabinet front edge stay on screen ([ADR 0006](adr/0006-default-framing-vertical-fit.md)) |
| Horizontal orbit | Full 360° | Back and side views allowed |
| Elevation, minimum | −10° | "Crouching by the cabinet"; plus a hard rule: camera height never below the cabinet top |
| Elevation, maximum | 85° | Near top-down; 90° avoided to prevent the view flipping |
| Zoom distance | 0.6× to 2.5× the default distance | Scaled by tank size |
| Collision | Camera never enters the tank (base to rim top; the open top is free above the rim plane), the cabinet, the floor or the lamp, each plus a 0.05 m margin | Room walls are not obstacles: the wall cutaway hides them. The view line and the look-at pivot never change; the camera is held at the smallest distance at least the requested one that is outside every solid, so it is pushed out, never pulled toward the pivot; the requested pose is kept ([ADR 0009](adr/0009-build-camera-collision-analytic-solids.md)) |
| Near plane | 0.03 m | The collision margin is at least 1.3 × the near plane |
| Smoothing | Damped interpolation, about 0.15 s | Toggle in settings for players sensitive to motion |
| Field of view | 50° | Horizontal angle at 16:9 ([ADR 0005](adr/0005-camera-fov-reference-and-default-framing.md)); adjustable 40–70° in settings |

**Controls (mouse and keyboard):** right-drag orbits, mouse wheel zooms, middle-drag pans, `Home` resets to the front view, `Q`/`E` orbit in 45° steps, `R`/`F` raise and lower elevation. Left mouse stays reserved for selecting and placing items. All bindings are remappable.

**Reserved keys:** a new binding must not collide with these, with or without modifiers unless
noted. Build camera: right and middle mouse, mouse wheel, `Q`, `E`, `R`, `F`, `Home` (all without
modifiers; with Ctrl, Alt, Shift or Meta they do nothing). Selection and placement: left mouse,
`Comma` and `Period` (rotate; alone for the 15° step or with Shift for the 1° fine step, the one
modifier exception, ADR 0008 Amendment 1; with Ctrl, Alt or Meta they do nothing), `Delete`
(deletes the selected item; no modifier, Shift+Delete does nothing; ADR 0008 Amendment 2).
Global: `Esc` (`ui_cancel`: closes panels and dialogs, leaves photo mode; when nothing is left to step back from it opens the in-game menu, ADR 0008 Amendment 3), `Ctrl+Z` (undo) and
`Ctrl+Y`, `Ctrl+Shift+Z` (redo), bound to the key label, not the key position, so they stay the
same on a Hungarian keyboard (ADR 0008 Amendment 2). Photo mode: `P`, `WASD`, `Space`, `Ctrl`, `Shift`, `Enter`, mouse wheel (field of view;
the build camera is not driven while photo mode is active). A test checks that no two input map
actions share an event.

**The cabinet:** a simple stylized aquarium cabinet sits under the tank in a cozy room corner. It explains the lower camera limit visually and can become customizable later (wood colours, styles).

### Photo mode (may enter the tank)

Photo mode is a free camera for composing pictures, including underwater shots between plants and fish.

- **Entering:** a photo-mode button or `P` key; the UI hides, the camera keeps its current position, and a minimal photo toolbar appears.
- **Movement:** free fly with `WASD` plus mouse look, `Space`/`Ctrl` for up/down, `Shift` for slow movement, mouse wheel for field of view.
- **Allowed space:** the room around the tank plus the water volume of the tank. Inside the water, the camera keeps a margin of 1 cm from glass and the water surface and 2 cm above the substrate surface, and is pushed out of decorations and plants by collision.
- **Getting in:** the camera enters the water through the open top or straight through the glass walls. When it crosses a pane, it skips the glass thickness in a single step, so it never stops inside the glass or takes a picture from there. Crossing the glass switches the underwater effect on or off instantly. A "Dive in" shortcut moves the camera smoothly from its current position to just below the water surface.
- **Underwater look:** when the camera is below the water line, an underwater effect switches on: depth-based colour tint and fog, moving caustic light, floating particles, and a gentle wobble. Looking up at the surface shows a bright, rippled surface.
- **Photo tools:** pause the fish (freeze time), depth of field with focus distance, a few cozy colour filters, frame overlays (rule of thirds), and hide or show the cabinet and room.
- **Taking a picture:** `Enter` or the shutter button saves a PNG at screen resolution or 2× to a "Cozy Aquarium" subfolder inside the player's Pictures folder, never directly into Pictures itself, and shows a small confirmation. The game creates the subfolder on the first photo. It finds the Pictures folder through the operating system (Godot's system-directory function) rather than a fixed path, because Windows can move Pictures, for example into OneDrive. Photos are independent of game saves: loading or deleting a save never touches them.
- **Leaving:** `Esc` returns to the build camera at its last orbit position.

### Acceptance criteria (camera epic)

- Given the build camera, when the player drags to orbit downward, then the camera stops at −10° elevation and never drops below the cabinet top.
- Given the build camera, when the player orbits to 85° elevation and keeps dragging, then the view stays stable and does not flip.
- Given any camera position, when the player presses `Home`, then the camera returns smoothly to the default front view.
- Given the build camera, when the player zooms in, then the camera never passes through the glass.
- Given photo mode, when the player flies through a glass wall from outside, then the camera enters the water, the underwater effect turns on, and the camera never comes to rest inside the glass.
- Given photo mode above the tank, when the player flies down through the water surface, then the camera enters the water and the underwater effect turns on.
- Given photo mode underwater, when the player flies into a rock or plant, then the camera slides along it instead of entering it.
- Given photo mode, when the player takes a photo, then a PNG appears in the "Cozy Aquarium" subfolder of the Pictures folder and no UI is visible in it.

## Unicode, localization and fonts

All text is Unicode end to end: UTF-8 files, Godot's Unicode strings, gettext translations, and a font stack that falls back to Noto fonts so that any script, including Chinese, Japanese and Korean, renders instead of showing empty boxes.

The files named in this section are created with the repository, not before: `.editorconfig` and `.gitattributes` in the repository skeleton (GitHub repository setup → Create the repository, backlog issue 2), and the `game/localization/` files in backlog issue 7.

### Encoding rules

- Every text file in the repository (scripts, scenes, `.po`, JSON, Markdown) is UTF-8 without BOM with LF line endings, enforced by `.editorconfig` and `.gitattributes`.
- Save files and settings are written as UTF-8.
- Godot's advanced text server (the default) handles complex shaping and right-to-left text, so later languages such as Arabic need no engine change.
- Player-typed text (aquarium names, fish nicknames) accepts any Unicode input, including Windows IME input for CJK. This is why CJK-capable fonts are needed even while the UI itself is only English and Hungarian.

### Language handling

| Item | Rule |
| --- | --- |
| Default language | English |
| Selectable at launch | English, Magyar (Hungarian), each shown in its own language in the menu |
| First start | Use the Windows display language if it is supported, otherwise English. Only the locale that Godot reports is read (`OS.get_locale()`): its language part before the first `_` or `-`, compared case-insensitively, so `hu`, `hu_HU`, `hu-HU` and `hu_Latn_HU` give Magyar and anything else, including an empty value, gives English. No registry, `reg.exe` or other process |
| Storage | Selected language saved in `user://settings.cfg`, section `[general]`, key `language` (`en` or `hu`), only when the player sets a language; switching applies immediately without restart. A missing, unsupported or damaged value means first start, and it stays on disk until the player next sets a language |
| Language API | Autoload `Localization`: `get_supported_languages()` (`en`, `hu`), `get_language_display_name(code)`, `get_language()`, `set_language(code)` returning `OK` or `ERR_INVALID_PARAMETER`, and `get_last_save_error()` (the result of the last settings write, `OK` until one fails; set before the signal). A change emits `EventBus.language_changed(language)` once, after the locale switched. UI calls only this API and holds no language logic |
| Source strings | Never in code or scenes: only translation keys through `tr()` and `tr_n()`. A text that code builds (inserted numbers, plurals) is rebuilt on `NOTIFICATION_TRANSLATION_CHANGED`, and its control, like any control showing player text, has auto-translate turned off |
| Key convention | Lower case, dot-separated `area.subject.detail`, `_` inside a segment, only `a-z 0-9 _ .`, at least two segments (for example `save.error.not_found`, `menu.main.new_aquarium`, `fish.neon_tetra.name`). No `msgctxt`. Checked by `tools/scripts/check_translations.py` |
| Key areas | `menu`, `save`, `settings`, `language`, `tank`, `substrate`, `fish`, `item`, `ui`, `photo`, `datetime`, `number`, `unit`, `placement`. The same list is `ALLOWED_AREAS` in `check_translations.py`; an issue that needs a new area adds it to both in its own pull request |
| Plural keys | `<key>` for the singular and `<key>.plural` for the plural, used with two literals: `tr_n("fish.count", "fish.count.plural", n)`. A last segment `plural` is reserved for this. Both `.po` files use `Plural-Forms: nplurals=2; plural=(n != 1);` |
| Non-literal keys | `tr(x.name_key)` and `tr(entry_key)` are allowed only for an identifier or member access whose last name is `key` or ends in `_key`; the plural form is `tr_n(e, e + ".plural", n)` with the same expression `e`. Any other non-literal key fails `generate_pot.py` |
| Files | `game/localization/messages.pot` (generated by `python tools/scripts/generate_pot.py` from literal `tr()`/`tr_n()`/`atr()`/`atr_n()` keys in scripts, `text`/`tooltip_text`/`placeholder_text`/`title` in scenes, catalog `*_key` fields and `extra_keys.txt`; sorted, no references or dates, never edited by hand), `en.po` (English text under the key), `hu.po`, `extra_keys.txt` (keys that exist only at run time). UTF-8 without BOM, LF |
| Fallback | `internationalization/locale/fallback` is `en`: a key missing or empty in `hu.po` shows the English text, and a key in neither file shows the key itself. CI makes sure the player never relies on either |
| Test keys | Fixture keys live in test-only `.po` files under `game/tests/fixtures/localization/`, loaded and removed by the tests; they are never in `messages.pot`, `en.po` or `hu.po` and never ship |
| Date and time | Follows the game language, never the Windows region: numbers only, no month or day names, no AM or PM. English date `2026-11-01`, Hungarian `2026. 11. 01.`; time 24-hour `HH:mm` with two-digit hours (`09:05`) in both; date plus time is the date, one space, the time. Only `LocalFormat` (`game/systems/localization/local_format.gd`, reached through `Localization.local_format()`) formats dates, times and numbers, and only it reads the time zone (`Time.get_time_zone_from_system`); a scan test enforces both. Stored values stay UTC `YYYY-MM-DDTHH:MM:SSZ`; display never changes them. Input is that stored form or Unix seconds up to `9999-12-31T23:59:59Z`; anything else shows `datetime.unknown`. Past timestamps use the current offset plus a built-in EU DST rule (last Sunday of March 01:00 UTC inclusive to last Sunday of October 01:00 UTC exclusive, +1 h): the standard offset is the current offset minus 1 h inside the DST period, else the current offset, and only a standard offset of UTC+0, +1 or +2 gets the rule; any other zone uses the current offset for every timestamp. No time zone database, so past times outside the EU, and in zones that look like EU ones (Moscow or Turkey in summer, Azores, Iceland), may be one hour off; the helper doc comment lists these limits. A label rebuilds its text on a language change; the helper keeps no state |
| Numbers and units | Metric; decimal separator follows the game language (3.5 cm in English, 3,5 cm in Hungarian), through `LocalFormat.format_number(value, decimals)`. The caller sets 0 to 6 decimals (outside values are clamped) and exactly that many are always shown. Rounding is half away from zero, judged on the shortest decimal text that reads back as the same value (1.15 to one decimal gives 1.2, 2.675 to two gives 2.68). Full digits, no exponent, no digit grouping, a leading `-` for negatives and never `-0`; NaN and infinity show `number.unknown`. The helper returns the number only; unit text is a `tr()` key with a placeholder, owned by the first UI issue that shows the quantity |
| Species names | Translated common name plus the Latin scientific name, which is never translated |

### Font stack

| Layer | Purpose | Candidate (license) |
| --- | --- | --- |
| 1. Display / UI font | Cozy rounded look for Latin, including Hungarian ő and ű | Nunito (SIL OFL), decided in #19; variable font (weight axis), used at weight 400; covers all of Latin Extended-A except U+0133 (ĳ) and U+017F (ſ), which come from layer 2, Noto Sans (owner decision in #19) |
| 2. Latin, Cyrillic, Greek fallback | Wider European coverage | Noto Sans (SIL OFL), slim variable font (weight axis), used at weight 400 |
| 3. CJK fallback | **Deferred to #78.** Not in the chain until #78 decides how CJK is covered | Bundled Noto Sans CJK SC, TC, JP and KR (SIL OFL), or an on-demand download; B08 ships no CJK font |
| 4. Last resort | Anything not covered above, such as CJK (until #78), emoji or rare scripts | Godot `SystemFont`, which uses fonts installed in Windows; `allow_system_fallback` stays on, so Windows fonts also cover CJK and emoji that no layer has |

D8 stays the goal; B08 (#19) is a deliberate partial step: Latin, Cyrillic and Greek bundled, CJK only through `SystemFont` and OS fallback until #78.

The fallback chain is set once in the global UI theme (project setting `gui/theme/custom`), so every control inherits it and no control sets its own font. Font files live in `game/assets/fonts/`, are imported as dynamic fonts (glyphs rasterised on demand) with compression on, and B08 ships about 1 MB of them. The size concern applies to #78: CJK fonts are roughly 15–20 MB each, and #78 decides between shipping them compressed and downloading them on demand. There is no size limit; a pull request that adds fonts reports the font and build size.

### Quality gates

- **Pseudo-localization:** Godot's built-in pseudo-localization runs in a CI test that lengthens every string by about 40% and adds accented characters, then checks screenshots for overflow and missing glyphs.
- **Translation check:** CI (`tools/scripts/check_translations.py` in the lint job) fails if `messages.pot` is missing or out of date with the code, a key breaks the key convention or the area list, a key in `messages.pot` is missing, empty or fuzzy in `en.po` or `hu.po`, a `.po` file holds a key that is not in `messages.pot`, or a file has a wrong `Language` or `Plural-Forms` header, a BOM or CRLF line endings.
- **Glyph test:** one shared sample table drives a GdUnit test and a developer glyph test scene. Hungarian, Cyrillic and Greek rows are asserted through the font API to come from a bundled layer, and Hungarian from layer 1 alone. CJK and emoji rows are informational (recorded, never asserted) until #78.
- **Translation review:** the AI drafts Hungarian translations (Haiku 5.5 for volume, Opus 5.6 for anything tricky); you review them in a pull request before merge.

## Art and asset pipeline

Assets are produced mainly as code: Python scripts run Blender in the background to generate stylized models from parameters, so the AI can create, change and regenerate them, and every asset is versioned and reviewable like source code.

The `tools/blender/` and `game/assets/` folders and `docs/asset-licenses.md` are created with the repository skeleton (GitHub repository setup → Create the repository, backlog issue 2), and the art style rules live in `docs/art-style.md` (issue #60). The first generator script arrives with backlog issue 10.

### Sources, in order of preference

1. **Procedural generation in Blender (primary).** One script per asset family: a parametric fish generator (body length, height, tail and fin shapes, colour pattern), rock and pebble generators, driftwood, and plant generators (stem count, leaf shape, height). Each species or item is a small parameter file, and the script exports a `.glb` file into `game/assets/`.
2. **CC0 asset packs.** Public-domain packs, adapted to `docs/art-style.md` in Blender, for example from Quaternius or Kenney, for furniture, room props and fallback decorations. CC0 needs no attribution and allows any use.
3. **AI 3D generators (optional).** For a few unique hero pieces only, such as a sunken ship or treasure chest. Outputs are brought within the budgets and style of `docs/art-style.md` in Blender, and each tool's terms are checked before use.
4. **Hand-made by a human artist (optional).** Possible at any time; the pipeline accepts any `.glb`.

### Style rules

`docs/art-style.md` is the single source of truth for the art style: shading, triangle budgets, colouring, rendering and look, and the quality bar. `CLAUDE.md` points to it and does not repeat the rules. The visual style decision (D5) is recorded in [ADR 0002](adr/0002-visual-style.md).

### Pipeline commands

```powershell
# Generate all fish from their parameter files and export .glb into the Godot project
blender --background --python tools/blender/generate_fish.py -- --all

# Regenerate one species
blender --background --python tools/blender/generate_fish.py -- --species neon_tetra
```

Godot imports `.glb` files automatically when the project opens or when CI runs `godot --headless --import`.

### Audio

Ambient water, bubbles, filter hum, soft UI sounds and calm music come from CC0 libraries (for example Kenney audio packs, or Freesound filtered to CC0). Every sound file is logged like any other asset. AI music or sound tools may be used if their terms allow free distribution.

### Asset license log

Every file in `game/assets/` and every addon in `game/addons/` gets a row in `docs/asset-licenses.md` in the same pull request that adds it, whether generated in-house or third-party. CI fails if a file in `game/assets/` or an addon folder or file in `game/addons/` has no matching row.

| File | Source | Author | License | Link | Added |
| --- | --- | --- | --- | --- | --- |
| assets/room/cabinet\_01.glb | Example CC0 pack | Pack author | CC0 1.0 | Pack's page | Date added |

## Windows 11 development environment setup

The whole environment installs in about an hour from one PowerShell window, mostly with `winget`; Godot is installed manually so that your machine and CI use exactly the same pinned version.

### Step 0 – Before you start

- [ ] Windows 11 x64 fully updated (Settings → Windows Update).
- [ ] Latest graphics driver from NVIDIA, AMD or Intel. Godot's Forward+ renderer needs Vulkan or Direct3D 12 support.
- [ ] At least 30 GB free disk space.
- [ ] Administrator rights on the machine.
- [ ] Your **personal** GitHub username and password (plus two-factor device) at hand.
- [ ] Your Claude account with a plan that includes Claude Code (Pro or Max).
- [ ] Optional: enable **Developer Mode** (Settings → System → For developers) so Git can create symbolic links.

### Step 1 – Terminal

Windows Terminal ships with Windows 11. Install PowerShell 7, then use it for every command in this guide.

```powershell
winget install --id Microsoft.PowerShell -e
```

Open **Windows Terminal**, open Settings, and set **PowerShell** (not "Windows PowerShell") as the default profile.

### Step 2 – Install the tools

```powershell
winget install --id Git.Git -e                       # Git for Windows, includes Git LFS and Git Bash
winget install --id GitHub.cli -e                    # gh: GitHub from the command line
winget install --id Microsoft.VisualStudioCode -e    # code editor for reading code and diffs
winget install --id BlenderFoundation.Blender -e     # 3D asset generation
winget install --id Python.Python.3.12 -e           # for gdtoolkit and pre-commit
winget install --id OpenJS.NodeJS.LTS -e            # OPTIONAL: only needed for the Godot MCP server (Step 10)
```

Close and reopen the terminal afterwards so the new programs are on your PATH.

### Step 3 – Configure Git

Use the name and the private "noreply" email of your personal GitHub account (GitHub → Settings → Emails → "Keep my email addresses private" shows it).

```powershell
git config --global user.name "Your Name"
git config --global user.email "12345678+yourname@users.noreply.github.com"
git config --global init.defaultBranch main
git config --global core.autocrlf false        # line endings are controlled by .gitattributes
git config --global pull.rebase true
git config --system core.longpaths true        # run in an administrator terminal
git lfs install
```

### Step 4 – Connect GitHub with your personal account

Your Claude account and your GitHub account are completely independent. Claude Code uses whatever Git and GitHub credentials are set up on your machine, so every commit, issue and pull request it creates belongs to your personal GitHub account.

```powershell
gh auth login
# ? Where do you use GitHub?            GitHub.com
# ? Preferred protocol for Git?          HTTPS
# ? Authenticate Git with credentials?   Yes
# ? How would you like to authenticate?  Login with a web browser
gh auth setup-git
gh auth status          # must show your personal account as active
```

When the browser opens, check that you are signed in to the **personal** GitHub account before approving. If you also use another GitHub account on this machine, `gh auth login` can store both, and `gh auth switch` changes the active one. Always confirm with `gh auth status` before a work session.

### Step 5 – Install Godot (pinned version)

1. Download the **standard** (not .NET) Windows 64-bit zip of the latest stable Godot 4 release from godotengine.org. Note the exact version number (the project uses 4.7.2). It is recorded later in `docs/adr/0001-engine.md`, when Claude Code creates the repository skeleton (GitHub repository setup → Create the repository, backlog issue 2); CI uses the same number.
2. Create the folder `C:\Tools\Godot` and extract both files there: the editor `.exe` and the `_console.exe`.
3. Rename them to `godot.exe` and `godot_console.exe`.
4. Add `C:\Tools\Godot` to your PATH:

```powershell
[Environment]::SetEnvironmentVariable("Path", [Environment]::GetEnvironmentVariable("Path", "User") + ";C:\Tools\Godot", "User")
```

5. Reopen the terminal, then check: `godot_console --version`.
6. Install the export templates. Use a throwaway project:
   1. Run `godot.exe` from `C:\Tools\Godot`. The **Project Manager** opens first
   2. Click **Create**, name the project `scratch`, choose any empty folder, keep the **Forward+** renderer, and click **Create & Edit**.
   3. In the editor's top menu bar, click **Editor → Manage Export Templates…**
   4. Click **Download and Install** with the default "Best available mirror". The download is large, roughly a gigabyte, so allow a few minutes.
   5. When the dialog shows the version as installed, close Godot and delete the `scratch` folder.

Export templates are precompiled versions of the Godot engine for each platform, without the editor parts. When you build the game, Godot packs your scenes, scripts and assets into the Windows template to produce the standalone `CozyAquarium.exe`; without templates, the game runs inside the editor but cannot be built. They are stored in `%APPDATA%\Godot\export_templates\`, in a folder named after the version. Only local builds need them: the CI pipeline downloads its own copy, so this step can also wait until Claude Code has created the real project.

Upgrading Godot later is a deliberate decision: a new ADR, a pull request that changes the version in CI, and a full test run.

### Step 6 – Blender on the PATH

```
# Adjust the version folder to the one winget installed
[Environment]::SetEnvironmentVariable("Path", [Environment]::GetEnvironmentVariable("Path", "User") + ";C:\Program Files\Blender Foundation\Blender 5.2", "User")
```

Reopen the terminal and check `blender --version`.

### Step 7 – Python tools

```powershell
py -m pip install --upgrade pip
py -m pip install "gdtoolkit==4.5.0" pre-commit
gdlint --version
pre-commit --version
```

### Step 8 – VS Code extensions

```powershell
code --install-extension geequlim.godot-tools
code --install-extension EditorConfig.EditorConfig
code --install-extension GitHub.vscode-pull-request-github
code --install-extension ms-python.python
```

In Godot in a throwaway project, open Editor → **Editor Settings → Network → Language Server** and keep port 6005. VS Code's godot-tools then shows errors and code navigation while the Godot editor is open.

### Step 9 – Install Claude Code

The native Windows installer is the recommended method ([Claude Code setup docs](https://code.claude.com/docs/en/setup.md)). Because Git for Windows is already installed, Claude Code uses Git Bash for its shell commands; without it, it falls back to PowerShell.

```powershell
irm https://claude.ai/install.ps1 | iex
```

Close and reopen the terminal, then:

```powershell
claude --version
claude                 # first start: sign in with your Claude account in the browser
```

Inside Claude Code, `/model` switches between Sonnet 5.6 and Opus 5.6. The Claude Desktop app also includes Claude Code if you prefer a window to a terminal; the Desktop steps are described in GitHub repository setup → Create the repository, and work the same way for every later issue.

**If `claude` is not recognized** after installation:

1. Close Windows Terminal completely, every tab, and open it again. New tabs inherit the PATH of the running Windows Terminal app, so closing one tab is not enough.
2. If it still fails, check whether the program was installed:

```powershell
Test-Path "$env:USERPROFILE\.local\bin\claude.exe"
```

3. `True` means Claude Code is installed but not on your PATH. Add the folder to your user PATH, then restart Windows Terminal again:

```powershell
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
[Environment]::SetEnvironmentVariable("Path", "$userPath;$env:USERPROFILE\.local\bin", "User")
```

4. `False` means the installation did not complete. Run the install command again and read its output for error messages.
5. Still failing: see the troubleshooting section of the [Claude Code setup docs](https://code.claude.com/docs/en/setup.md).

**A note on the PATH commands in this guide:** earlier versions of Steps 5 and 6 wrote `$env:Path` into the user PATH. That copies the whole system PATH into the user PATH. It works, but creates duplicates. If you ran those older commands, clean up later in **Settings → System → About → Advanced system settings → Environment Variables**: in the user `Path`, remove entries that also appear in the system `Path`.

### Step 10 – Optional tools

- **Poedit** (poedit.net) to review `.po` translation files comfortably.
- **itch.io account** and the `butler` command line tool, needed once releases start (see CI/CD).
- **A Godot MCP server** (community project) that lets Claude Code launch the game and read its errors directly. Installation steps follow below.

#### Optional: Godot MCP server

The recommended server is **Coding-Solo/godot-mcp** ([GitHub](https://github.com/Coding-Solo/godot-mcp)). It lets Claude Code launch the Godot editor, run the project in debug mode, capture its output and stop it. It is a community project, made by neither Godot nor Anthropic, so treat it like any third-party code running on your machine.

1. **Install Node.js.** Node.js is required only for this optional server, which runs through `npx`. Skip this if you installed it in Step 2.

```powershell
winget install --id OpenJS.NodeJS.LTS -e
```

Close Windows Terminal completely, reopen it, and check with `node --version`.

2. **Register the server with Claude Code.** Run this inside `C:\Dev\cozy-aquarium`:

```powershell
claude mcp add godot -e GODOT_PATH=C:\Tools\Godot\godot.exe -- cmd /c npx -y @coding-solo/godot-mcp
```

`cmd /c` is the wrapper Claude Code generally needs on native Windows to start `npx`-based servers; if the server does not connect, try the command without it. The default local scope keeps this configuration on your machine only. Do not use `--scope project`: it would write your local Godot path into a shared file in the public repository. Because nothing is written to the repository, no separate branch is needed for evaluation.

3. **Check that it works.** Restart Claude Code and type `/mcp`; the `godot` server must show as connected. Then ask: *"Use the Godot MCP server to tell me the installed Godot version."* It must report 4.7.2.
4. **Pin the version.** `npx -y` always fetches the newest release, so new third-party code could run without notice. After a successful test, look up the current version on the package's npm page, run `claude mcp remove godot`, and add it again with the version pinned: `@coding-solo/godot-mcp@<version>`.

A richer alternative, **hi-godot/godot-ai**, works inside the Godot editor itself (scenes, nodes) through an editor plugin and a Python server. It has more moving parts and a known Windows startup issue in its documentation; revisit it around milestone M1 if the simpler server is not enough.

### Step 11 – Verify everything

Run all checks at once and save the output to a file, because the repository and the board do not exist yet:

```powershell
& {
  git --version; git lfs version; gh auth status
  godot_console --version; blender --version
  py --version; gdlint --version; pre-commit --version
  claude --version; code --version
} *>&1 | Tee-Object "$HOME\env-check.txt"
```

The output appears on screen and is saved to `env-check.txt` in your user folder. `*>&1` makes sure messages that some tools print as errors, such as `gh auth status`, also end up in the file.

Every command must print a version number, and `gh auth status` must name your personal account.

The file becomes the first backlog issue, "Verify development environment and record versions", once the repository exists (GitHub repository setup → Create the repository) and the labels and board are set up (Project board → Create the board, Labels). Then, inside the repository folder:

```powershell
gh issue create --title "Environment verified" --label "type:chore" --body-file "$HOME\env-check.txt"
```

The board's auto-add rule puts the issue in Backlog; move it straight to Done, because the work is already complete.

## GitHub repository setup

The repository lives on your personal GitHub account and is created from the command line; protection rules make sure nothing reaches `main` without a pull request and a green CI run, no matter which AI wrote it.

### Public or private

| Option | Pros | Cons |
| --- | --- | --- |
| Public (recommended for a free game) | Unlimited free GitHub Actions minutes, including Windows and macOS runners; possible community contributions | Code and assets are visible to everyone |
| Private | Only you see it | Monthly free Actions minute cap; Windows and macOS runners consume it several times faster |

**Decision (D19): public.** On a free personal account, GitHub enforces branch rulesets only on public repositories, so a private repository would leave `main` unprotected.

If the repository was already created as private, switch it from the repository folder:

```powershell
gh repo edit --visibility public --accept-visibility-change-consequences
```

or in the browser: **Settings → General → Danger Zone → Change repository visibility → Make public**.

Before switching, check:

- [ ] No secrets were ever committed, including in old commits: no `.env` files, API keys, passwords or tokens. The `butler` key belongs only in GitHub Secrets.
- [ ] Every third-party asset is logged in `docs/asset-licenses.md` and allows public distribution.
- [ ] You are comfortable with the MIT license: anyone may reuse the code, with attribution.

After switching:

- [ ] **Settings → Rules → Rulesets:** the `main` ruleset shows as active.
- [ ] **Settings → Code security:** turn on secret scanning and push protection (free for public repositories). GitHub then blocks pushes that contain recognizable keys.
- [ ] **Settings → Actions → General:** keep the default that requires approval before workflows run for pull requests from outside contributors.

### Create the repository

```powershell
mkdir C:\Dev; cd C:\Dev
gh repo create cozy-aquarium --public --clone --description "A cozy 3D aquarium builder" --license mit
cd cozy-aquarium
```

The command above creates only an empty repository with a license file. Every other folder and file described in this document is created in the next step, the repository skeleton (backlog issue 2); until then, none of them exist.

1. Export this document as Markdown (click the doc's name → **Export** → Markdown).
2. In the cloned folder, create the `docs` folder by hand and save the export there, so Claude Code can read the specification. If the AI BA has already drafted `vision.md` and `glossary.md`, save them into `docs` too.

```powershell
mkdir docs
Move-Item "$HOME\Downloads\<exported file name>.md" docs\architecture.md
```

3. Start Claude Code in the repository folder (`claude`) and give it this task:

> Create the repository skeleton described in docs/architecture.md, sections "Repository layout", "GitHub repository setup" and "Project board": all folders; .gitattributes, .gitignore, .editorconfig, .pre-commit-config.yaml, CLAUDE.md and README.md; docs/adr/0001-engine.md recording Godot version \<your version from Step 5>; docs/asset-licenses.md with only the table header; .github/ISSUE\_TEMPLATE with feature.yml, bug.yml and test.yml; .github/pull\_request\_template.md; and an empty Godot 4 project in /game with the Forward+ renderer. Commit any files already in docs/. Open a pull request.

Note: this skeleton step has already been done once for this repository. The live `.editorconfig` and `.pre-commit-config.yaml` already exist in the repository root and are the source of truth; do not recreate or overwrite them from this document, also not when asked to create the skeleton on a fresh clone. The subsections below quote them only as the initial skeleton templates.

**Using the Claude Desktop app instead of the terminal** (it includes Claude Code, so no separate install is needed):

1. Open the Claude Desktop app and click the **Code** tab at the top center of the window.
2. Choose **Local**, click **Select folder**, and pick `C:\Dev\cozy-aquarium`.
3. In the model dropdown next to the send button, choose **Opus 5.6** for the skeleton; Sonnet 5.6 is enough for most later issues.
4. Paste the task above into the message box and send it.
5. Approve the proposed changes. The Code tab starts in a permission mode where Claude proposes each file change and command (such as `git` and `gh`) and waits for your approval. Keep it for the first sessions; switch to a less interrupting mode once you trust the workflow.

The Desktop app uses the same Git and GitHub login as the terminal, so commits and pull requests still go to your personal account; `gh auth status` confirms it. Details: [Claude Code desktop quickstart](https://code.claude.com/docs/en/desktop-quickstart.md).

4. Review the pull request, merge it on GitHub, then run `git pull` locally.

The subsections below (.gitattributes to CLAUDE.md) are the contents Claude Code writes in step 3; you do not type them yourself.

### .gitattributes

This block is the initial skeleton template. The live file is `.gitattributes` in the repository root. It takes precedence over this template and may differ from it if it was changed later; read the live file, not this block.

```
* text=auto eol=lf

# Windows scripts keep CRLF
*.bat  text eol=crlf
*.cmd  text eol=crlf

# Binary assets in Git LFS
*.glb   filter=lfs diff=lfs merge=lfs -text
*.blend filter=lfs diff=lfs merge=lfs -text
*.png   filter=lfs diff=lfs merge=lfs -text
*.jpg   filter=lfs diff=lfs merge=lfs -text
*.webp  filter=lfs diff=lfs merge=lfs -text
*.ogg   filter=lfs diff=lfs merge=lfs -text
*.wav   filter=lfs diff=lfs merge=lfs -text
*.ttf   filter=lfs diff=lfs merge=lfs -text
*.otf   filter=lfs diff=lfs merge=lfs -text
```

### .gitignore

This block is the initial skeleton template. The live file is `.gitignore` in the repository root. It has changed since the skeleton and takes precedence over this template; read the live file, not this block.

```
# Godot 4 cache (re-created automatically); .import files ARE committed
.godot/

# Build output
build/
export/
*.pck
*.exe

# Python
__pycache__/
.venv/

# Editors and OS
.vscode/*
!.vscode/extensions.json
!.vscode/settings.json
Thumbs.db
.DS_Store

# Secrets, never committed
.env
*.key
```

### .editorconfig
This block is the initial skeleton template. The live file is `.editorconfig` in the repository root. It has changed since the skeleton and takes precedence over this template; read the live file, not this block.


```
root = true

[*]
charset = utf-8
end_of_line = lf
insert_final_newline = true
trim_trailing_whitespace = true

[*.gd]
indent_style = tab

[*.{json,yml,yaml,md}]
indent_style = space
indent_size = 2

[*.{bat,cmd}]
end_of_line = crlf
```

### Pre-commit hooks (.pre-commit-config.yaml)
This block is the initial skeleton template. The live file is `.pre-commit-config.yaml` in the repository root. It has changed since the skeleton and takes precedence over this template; read the live file, not this block.


```yaml
repos:
  - repo: https://github.com/Scony/godot-gdscript-toolkit
    rev: 4.5.0          # pinned at repository creation
    hooks:
      - id: gdformat
      - id: gdlint
  - repo: https://github.com/pre-commit/pre-commit-hooks
    rev: v5.0.0
    hooks:
      - id: check-merge-conflict
      - id: check-yaml
      - id: check-json
      - id: end-of-file-fixer
      - id: trailing-whitespace
      - id: check-added-large-files
        args: ["--maxkb=500"]   # large files must go through LFS
```

Run `pre-commit install` once per clone, in the repository folder; the live `.pre-commit-config.yaml` already exists in the repository root.

### Initial CLAUDE.md template (used once for the repository skeleton)

The live file is CLAUDE.md in the repository. It has changed since the skeleton and takes precedence over this template. Claude Code reads that file at the start of every session. It is the most important lever for consistent AI output, so you approve every change to it.

```markdown
# Cozy Aquarium – rules for AI contributors

## Product
Cozy 3D aquarium builder for PC. Mode 1 (cozy builder) only. Mode 2 (simulation) is future work:
never implement it, but keep its catalog fields intact. Read docs/vision.md and docs/glossary.md.

## Tech
- Godot 4.7.2, standard build, GDScript only, Forward+ renderer.
- Static typing everywhere: typed variables, parameters and return values. No untyped `var x = ...`
  unless the type is inferred with `:=`.
- Project root is /game. Run Godot as `godot_console --headless --path game`.

## Architecture rules
- The aquarium model (game/model) is pure data. No Node references in it.
- Every change to the model goes through a Command with do() and undo().
- Systems communicate through model signals or the EventBus autoload, never by direct reference.
- Catalog data lives in game/catalog as .tres resources. Never hard-code species or item data.
- Every visible string uses tr()/tr_n() with a key; add the key to en.po AND hu.po.
- Text files are UTF-8, LF line endings.

## Assets
- Art style rules in docs/art-style.md.
- Generate assets with tools/blender scripts where possible.
- Every file in game/assets/ and every addon in game/addons/ needs a row in docs/asset-licenses.md in the same PR, whether generated in-house or third-party.

## Workflow
- One issue = one branch = one pull request. Branch name: <issue-number>-<short-slug>.
- Read the issue's acceptance criteria first; ask in the issue if anything is unclear.
- Write or update GdUnit4 tests for every acceptance criterion that can be tested automatically.
- Before opening a PR run: gdformat --check, gdlint, and the full test suite headless.
- PR description: link the issue ("Closes #N"), list what changed, how to playtest, known limits.
- Never commit to main. Never change CLAUDE.md, CI workflows or the Godot version without an issue
  that explicitly asks for it.

## Commands
- Tests:   godot_console --headless --path game -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests --ignoreHeadlessMode
- Lint:    gdlint game && gdformat --check game
- Import:  godot_console --headless --path game --import
```

### Branch protection: main and develop

Two branches are protected: `main` holds released versions, and `develop` collects finished work (see AI team → Branches and gates). The free GitHub plan enforces these rulesets only because the repository is public (decision D19); on a private repository GitHub saves rulesets but does not enforce them.

After the AI team setup (backlog B43) is merged, Claude Code creates `develop` from `main`, and you update the rulesets and the settings below by hand (agents never change rulesets or repository settings). The table shows the result, so you can check it under **Settings → Rules → Rulesets**.

| Setting | `main` | `develop` |
| --- | --- | --- |
| Require a pull request before merging | Yes, 0 approvals | Yes, 0 approvals |
| Required status checks | `lint`, `test`, `build-windows`, `owner-gate` | `lint`, `test`, `build-windows`, `owner-gate` |
| Block force pushes and deletions | Yes | Yes |
| Require linear history | Yes | Yes |
| Bypass list | Empty | Empty |

The approvals stay at 0 because GitHub does not let you approve pull requests your own account opened, and Claude Code opens them under your account. Your control is the owner gate instead: for pull requests into `main` it always requires the `owner-approved` label, and for pull requests into `develop` it requires that label only when `needs:owner` is set.

In **Settings → General**:

- [ ] **Pull Requests:** enable **Allow auto-merge** and **Automatically delete head branches**.
- [ ] **Default branch:** set to `develop`, so new pull requests target it unless told otherwise.

### Claude on GitHub (optional, later)

Claude Code can install a GitHub app and workflow in your repository (run `/install-github-app` inside Claude Code), after which mentioning `@claude` in an issue or pull request starts work or a review in GitHub Actions. Authentication options and costs are described in the Claude Code docs; check them before enabling, because this runs on GitHub's servers and may need an API key or subscription token stored as a repository secret. Start with local Claude Code sessions and add this once the workflow is stable.

## Project board

One GitHub Projects board shows every feature, bug, test task and chore with its status; issues are the work items, epics are parent issues with sub-issues, and pull requests move cards automatically.

For this repository the skeleton pull request (GitHub repository setup → Create the repository, step 4) and the board setup are already done: Claude Code wrote the issue and pull request templates shown below in the skeleton step, and the commands in this section created the board, its fields and the labels. The commands stay here as a record; do not repeat them on a repository that already has the board, fields and labels.

Once the AI team is set up (backlog B43), the board keeper agent maintains the board: statuses, labels, fields and links. You no longer move cards yourself. **Human review** now means "waiting for the product owner": a `needs:decision` issue or a `needs:owner` pull request.

### Create the board

```powershell
gh auth refresh -s project            # allow gh to manage Projects
gh project create --owner "@me" --title "Cozy Aquarium"
```

Then in the browser, open the project and link it to the `cozy-aquarium` repository (project **Settings → Manage access / Linked repositories**).

### Fields

| Field | Type | Values |
| --- | --- | --- |
| Status | Single select | Backlog, Ready, AI in progress, Human review, Done |
| Priority | Single select | P0 must, P1 should, P2 could |
| Size | Single select | S (under half a day of AI work), M (about a day), L (split it) |
| Epic | Parent issue | Shown through GitHub sub-issues |
| Milestone | Repository milestone | M0 Foundation, M1 First playable, M2 Content, M3 Release 1.0 |

### Views

- **Board** grouped by Status: the daily view.
- **Backlog** table sorted by Priority, filtered to Status = Backlog or Ready.
- **By epic** table grouped by parent issue, showing progress per epic.
- **Tests** board filtered to the `type:test` label.
- **Bugs** table filtered to `type:bug`, sorted by Priority.

### Built-in automations (project Workflows menu)

- Item added to project → Status = Backlog.
- Pull request opened that links an issue → Status = Human review.
- Pull request merged → Status = Done; issue closed.
- Issue reopened → Status = Ready.
- Auto-add to project: every new issue in `cozy-aquarium`.

### Labels

```powershell
gh label create "type:feature"   --color 1D76DB --description "New player-facing capability"
gh label create "type:bug"       --color D73A4A --description "Something does not work as specified"
gh label create "type:test"      --color 0E8A16 --description "Test task: automated or manual playtest"
gh label create "type:chore"     --color C5DEF5 --description "Tooling, CI, refactoring, docs"
gh label create "type:asset"     --color FBCA04 --description "Models, audio, fonts, generator scripts"
gh label create "type:epic"      --color 5319E7 --description "Parent issue grouping stories"
gh label create "area:build"     --color BFD4F2
gh label create "area:fish"      --color BFD4F2
gh label create "area:camera"    --color BFD4F2
gh label create "area:ui"        --color BFD4F2
gh label create "area:i18n"      --color BFD4F2
gh label create "area:render"    --color BFD4F2
gh label create "area:ci"        --color BFD4F2
gh label create "mode:1"         --color EDEDED
gh label create "mode:2-impact"  --color EDEDED --description "Affects future simulation data"
gh label create "needs:decision" --color E99695 --description "Blocked on the product owner"
gh label create "needs:owner"    --color D93F0B --description "Waiting for the product owner: owner gate blocks merge until owner-approved"
gh label create "owner-approved" --color 0E8A16 --description "Set only by the product owner; lets a gated pull request through"
```

### Issue templates (.github/ISSUE\_TEMPLATE)

**feature.yml**

This block is the initial skeleton template. The live file is `.github/ISSUE_TEMPLATE/feature.yml`. It takes precedence over this template and may differ from it if it was changed later; read the live file, not this block.

```yaml
name: Feature / user story
description: A player-facing capability
labels: ["type:feature", "mode:1"]
body:
  - type: textarea
    id: story
    attributes:
      label: User story
      placeholder: As a <player>, I want <capability>, so that <benefit>.
    validations: { required: true }
  - type: textarea
    id: acceptance
    attributes:
      label: Acceptance criteria
      description: Given / When / Then, one per line, including edge cases.
    validations: { required: true }
  - type: textarea
    id: out_of_scope
    attributes:
      label: Out of scope
  - type: textarea
    id: tests
    attributes:
      label: Test notes
      description: What is tested automatically, what needs a manual playtest.
  - type: textarea
    id: mode2
    attributes:
      label: Mode 2 impact
      description: Any data or hooks the simulation will need later.
  - type: textarea
    id: design
    attributes:
      label: Mockups, references, links
```

**bug.yml** asks for: what happened, what was expected, steps to reproduce, build version, screenshot or video, and the log file from `%APPDATA%\Godot\app_userdata\Cozy Aquarium\logs`.

**test.yml** (for test tasks) asks for: what is tested, linked story, type (automated, manual playtest, visual check, performance), test steps, expected result, and the pass/fail record.

### Pull request template (.github/pull\_request\_template.md)

This block is the initial skeleton template. The live file is `.github/pull_request_template.md`. It takes precedence over this template and may differ from it if it was changed later; read the live file, not this block.

```markdown
Closes #

## What changed

## How to playtest
1. Download the Windows build from this PR's CI run (Artifacts).
2. ...

## Acceptance criteria
- [ ] (copied from the issue, ticked by the developer AI, verified by the product owner)

## Screenshots

## Known limitations
```

### Definition of Ready (checked by the AI BA before a story moves to Ready)

- [ ] User story with a clear player benefit.
- [ ] Acceptance criteria in Given / When / Then, including at least one edge or failure case.
- [ ] Out of scope stated.
- [ ] Size S or M (L must be split).
- [ ] Dependencies linked; no open `needs:decision` label.
- [ ] New visible strings and new assets named.
- [ ] Mode 2 impact considered.

### Definition of Done (checked by the AI reviewer and you before merge)

- [ ] All acceptance criteria met and ticked in the pull request.
- [ ] Automated tests added or updated; CI green (lint, tests, Windows build).
- [ ] No new warnings in the Godot output.
- [ ] All new strings translated in `en.po` and `hu.po`.
- [ ] New assets logged in `docs/asset-licenses.md`.
- [ ] You have playtested the Windows build from the pull request.
- [ ] Docs, ADRs or `CLAUDE.md` updated if behaviour or rules changed.

## CI/CD pipelines

Two GitHub Actions workflows do all checking and shipping: `ci.yml` lints, tests and builds every pull request into a downloadable Windows build, and `release.yml` publishes a tagged version to itch.io for Windows, Linux and macOS.

`.github/workflows/ci.yml`, `game/export_presets.cfg` and GdUnit4 in `game/addons/` already exist; Claude Code created them in backlog issues 3 and 4. The scripts in `tools/scripts/` exist too; the table in "Every file and folder" lists them with their origin issues. `release.yml` and `visual.yml` do not exist yet; they follow in backlog issue 40 and backlog issue 42.

| Workflow | Trigger | Jobs | Result |
| --- | --- | --- | --- |
| ci.yml | Every pull request and push to `main` or `develop` | lint (with the version checks of #204) → test → build-windows (stamps the version) → smoke-windows | Green check required for merge; Windows zip as a run artifact (kept 14 days) |
| release.yml | Tag `v*` (for example `v0.3.0`) | build Windows, Linux, macOS → upload to itch.io | New version on itch.io; GitHub Release with zips and changelog |
| visual.yml (later) | Nightly and on demand | Render fixed camera shots with a software renderer, compare to approved screenshots | Report with differences; AI reviewer comments on suspicious changes |

The AI team setup (backlog B43) adds four small workflows around these two:

| Workflow | Trigger | What it does |
| --- | --- | --- |
| prerelease.yml | Push to `develop`, after CI succeeded | Takes the Windows build of that CI run and replaces the GitHub pre-release `develop-latest` with the new zip |
| owner-gate.yml | Pull request opened, updated, edited (base branch changed), labeled or unlabeled | Runs labeler.yml first, then the required check: fails for pull requests into `main` without `owner-approved`, and for pull requests into `develop` that have `needs:owner` without `owner-approved` |
| labeler.yml | Called by owner-gate.yml | Adds `needs:owner` when the change touches gated paths (see AI team → Branches and gates), and calls notify-owner.yml when it does |
| notify-owner.yml | `needs:decision` or `needs:owner` added: issue `labeled` event, pull request `labeled` event (`pull_request`), or called by labeler.yml when it adds `needs:owner` | Posts a bot comment that @mentions you, so GitHub notifies you |

All builds run on Ubuntu runners: Godot exports Windows, Linux and macOS builds from Linux, which is faster and cheaper than Windows runners. The macOS build is unsigned, which itch.io allows; players must right-click → Open the first time.

### ci.yml

This block is the initial skeleton template. The live file is `.github/workflows/ci.yml`. It has changed since the skeleton and takes precedence over this template; read the live file, not this block.

```yaml
name: CI
on:
  pull_request:
  push:
    branches: [main, develop]

env:
  GODOT_VERSION: "4.7.2"        # must match docs/adr/0001-engine.md

jobs:
  lint:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with: { python-version: "3.12" }
      - run: pip install "gdtoolkit==4.5.0"
      - run: gdformat --check game
      - run: gdlint game
      # further steps: see the live .github/workflows/ci.yml

  test:
    runs-on: ubuntu-latest
    needs: lint
    steps:
      - uses: actions/checkout@v4
        with: { lfs: true }
      - name: Install Godot
        run: |
          wget -q https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip
          unzip -q Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip
          sudo mv Godot_v${GODOT_VERSION}-stable_linux.x86_64 /usr/local/bin/godot
      - name: Import project
        run: godot --headless --path game --import
      - name: Run tests
        # exact GdUnit4 flags are verified in the CI setup issue for the pinned GdUnit4 version
        run: godot --headless --path game -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests --ignoreHeadlessMode
      - uses: actions/upload-artifact@v4
        if: always()
        with: { name: test-reports, path: game/reports }

  build-windows:
    runs-on: ubuntu-latest
    needs: test
    steps:
      - uses: actions/checkout@v4
        with: { lfs: true }
      - name: Install Godot and export templates
        run: |
          wget -q https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip
          wget -q https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_export_templates.tpz
          unzip -q Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip
          sudo mv Godot_v${GODOT_VERSION}-stable_linux.x86_64 /usr/local/bin/godot
          mkdir -p ~/.local/share/godot/export_templates/${GODOT_VERSION}.stable
          unzip -q Godot_v${GODOT_VERSION}-stable_export_templates.tpz
          mv templates/* ~/.local/share/godot/export_templates/${GODOT_VERSION}.stable/
      - run: godot --headless --path game --import
      - run: mkdir -p build/windows && godot --headless --path game --export-release "Windows Desktop" ../build/windows/CozyAquarium.exe
      - uses: actions/upload-artifact@v4
        with:
          name: CozyAquarium-windows-${{ github.sha }}
          path: build/windows
          retention-days: 14
```

### release.yml (outline)

1. Trigger on tags matching `v*`.
2. Install Godot and export templates (same steps as above; the AI moves them into a reusable composite action to avoid duplication).
3. Write the version from the tag into `project.godot` (`application/config/version`).
4. Export the presets `Windows Desktop`, `Linux` and `macOS`.
5. Install `butler` and push each build: `butler push build/windows yourname/cozy-aquarium:windows --userversion ${VERSION}` (and `:linux`, `:mac`).
6. Create a GitHub Release with the zips attached and release notes drafted by Claude Haiku 5.5 from the merged pull requests.

### Secrets and one-time setup

- [ ] Create an itch.io account and a project page "Cozy Aquarium" (can stay hidden or draft until the first public release).
- [ ] Generate a butler API key on itch.io (account settings → API keys).
- [ ] Store it in GitHub: `gh secret set BUTLER_API_KEY` (paste the key when asked). Secrets are never written in files or chats.
- [ ] Commit `game/export_presets.cfg` with the three presets; it must contain no passwords or keys.

### Versioning

Semantic versions: `0.x.y` until release 1.0. Minor version per milestone (`0.1` First playable, `0.2` Content, …), patch versions for fixes. The version appears on the main menu so playtest feedback always names the build.

## Repository files and when they are created

Apart from the license and the exported architecture document, every repository file in this guide is written by Claude Code, and none of them exist before the repository skeleton (backlog issue 2); this chapter lists them all in the order they appear.

**Source of truth:** once a file exists in the repository, the repository version wins over any example in this guide. The examples here (`.gitignore`, `CLAUDE.md`, `ci.yml` and the others) are the starting templates and are not kept in sync with later changes.

### The order of creation

This list records the order in which the repository files were first created; it is not a status list. The repository is the source of truth for what exists today.

1. **Windows setup, Steps 0–11:** installs tools on your machine only; no repository files yet.
2. **GitHub repository setup → Create the repository, steps 1–2:** `gh repo create` makes the empty repository with `LICENSE`; you add `docs/architecture.md` by hand.
3. **Repository skeleton (backlog issue 2):** Claude Code writes all configuration files, templates, documentation stubs, the folder tree and the empty Godot project in one pull request.
4. **Project board:** commands create the board, fields and labels on GitHub; no files change.
5. **CI and tests (backlog issues 3 and 4):** workflow, export presets, check scripts, GdUnit4.
6. **Feature issues (5 onward):** game code, catalog, translations, generators and later workflows, each in its own pull request.

### Every file and folder

This table records where each file is specified and which step or issue creates it; it is not the list of current files. Check the repository for the files that exist today; the repository is the source of truth.

| Path | Purpose | Specified in section | Created in | By |
| --- | --- | --- | --- | --- |
| `LICENSE` | MIT license | GitHub repository setup | Create the repository, step 1 | `gh repo create` |
| `docs/architecture.md` | Export of this document, the specification Claude Code reads | GitHub repository setup | Create the repository, step 2 | You |
| `docs/vision.md`, `docs/glossary.md` | Product vision and shared terms | AI team → Requirements flow | Drafted with the AI BA; saved in step 2 or committed later | AI BA and you |
| `.gitattributes` | Line endings, Git LFS file types | GitHub repository setup | Backlog issue 2 | Claude Code |
| `.gitignore` | Files Git ignores | GitHub repository setup | Backlog issue 2 | Claude Code |
| `.editorconfig` | UTF-8, LF, indentation | GitHub repository setup | Backlog issue 2 | Claude Code |
| `.pre-commit-config.yaml` | gdformat, gdlint and file checks before each commit | GitHub repository setup | Backlog issue 2 | Claude Code |
| `CLAUDE.md` | Rules for all AI contributors; points to docs/art-style.md for art style | GitHub repository setup; Art and asset pipeline | Backlog issue 2 | Claude Code; you approve changes |
| `README.md` | Project overview | GitHub repository setup | Backlog issue 2 | Claude Code |
| `docs/adr/0001-engine.md` | Engine decision and pinned Godot version | Purpose and decisions; Windows setup Step 5 | Backlog issue 2 | Claude Code, with your version number |
| `docs/art-style.md` | Art style rules and quality bar | Art and asset pipeline | Issue #60 | Claude Code; you approve changes |
| `docs/adr/0002-visual-style.md` | Visual style decision (D5) | Purpose and decisions | Issue #60 | Claude Code; you approve changes |
| `docs/mood-board.md` | Reference mood board: mood and polish only, links only, no rules | Art and asset pipeline | Issue #61 | Claude Code; you pick the direction |
| `docs/asset-licenses.md` | License log, header only at first | Art and asset pipeline | Backlog issue 2 | Claude Code |
| `.github/ISSUE_TEMPLATE/feature.yml`, `bug.yml`, `test.yml` | Issue forms | Project board | Backlog issue 2 | Claude Code |
| `.github/pull_request_template.md` | Pull request checklist | Project board | Backlog issue 2 | Claude Code |
| `game/project.godot` | Empty Godot 4 project, Forward+ renderer | GitHub repository setup | Backlog issue 2 | Claude Code |
| Folder tree: `game/` subfolders, `tools/blender/`, `tools/scripts/`, `docs/adr/` | Structure from "Repository layout" | Game architecture | Backlog issue 2 | Claude Code |
| `.github/workflows/ci.yml` | Lint, test, Windows build | CI/CD pipelines | Backlog issue 3 | Claude Code |
| `game/export_presets.cfg` | Windows, Linux, macOS export presets | CI/CD pipelines | Backlog issue 3 | Claude Code |
| `tools/scripts/check_translations.py`, `check_asset_licenses.py` | CI checks for translation keys and asset licenses | CI/CD pipelines | Backlog issue 3 | Claude Code |
| `tools/scripts/generate_pot.py` | Generates `game/localization/messages.pot` from the translation keys in scripts, scenes and catalog | Unicode, localization and fonts | Backlog issue 7 (#18, PR #73) | Claude Code |
| `tools/scripts/check_project_settings.py` | Pre-commit check that `game/project.godot` keeps the settings the editor would drop | GitHub repository setup | Issue #80 (PR #83) | Claude Code |
| `tools/scripts/check_godot_log.py` | CI gate that fails an import, test or export step on unexplained engine output (leaks, engine errors and warnings, output outside a test case) | CI/CD pipelines | Issues #88 (PR #89) and #93 | Claude Code |
| `game/addons/gdUnit4/`, `game/tests/` | Test framework and first test | Technology stack | Backlog issue 4 | Claude Code |
| `game/model/` | Aquarium model, Command base class, command history, uid generator | Game architecture | Backlog issue 5 | Claude Code |
| `game/systems/event_bus.gd` and its autoload entry in `game/project.godot` | EventBus autoload | Game architecture | Backlog issue 5 | Claude Code |
| `game/model/save_codec.gd`, `save_result.gd`, `save_migrations.gd`, `save_rules.gd`, `save_json.gd`, `decimal_double.gd` | Pure save codec: JSON text to model and back, versions, migrations, validation; own strict JSON reader and writer with exact float conversion | Game architecture | Backlog issue 6 | Claude Code |
| `game/systems/save_store.gd` | Save file I/O: path policy, safe write, clock, load into the live model | Game architecture | Backlog issue 6 | Claude Code |
| `game/localization/messages.pot`, `en.po`, `hu.po` | Translations | Unicode, localization and fonts | Backlog issue 7 | Claude Code; you review Hungarian |
| `game/assets/fonts/` (Nunito, Noto Sans, OFL texts); `game/ui/theme/` theme, `game/ui/fonts/` font layer helper, `game/ui/dev/` glyph sample table and glyph test scene | Font stack and fallbacks | Unicode, localization and fonts | Backlog issue 8 | Claude Code |
| `tools/blender/generate_fish.py` | First asset generator | Art and asset pipeline | Backlog issue 10 | Claude Code |
| `game/catalog/` schema scripts and `.tres` data | Species and item definitions | Game architecture | Backlog issue 23 and the content issues | Claude Code |
| `game/systems/saves/` (`SaveSlots`, `SaveLabels`, `AquariumSession`, `SaveSlotInfo`, `Autosaver`, `AutosaveJob`), `game/ui/menu/`, `game/ui/saves/` | Save slots, save labels, autosave, the in-game menu, the slot list, the slot picker, the name step and their dialogs | Game architecture (ADR 0018, ADR 0019) | Issues #214, #215, #241, #242 | Claude Code |
| `game/version.cfg` | Game version MAJOR.MINOR.PATCH, read by `GameVersion` and `VersionLabel` | Versioning (ADR 0017) | Issue #204 | Claude Code |
| `tools/scripts/game_version.py` | Version helper (`bump`, `repair`) and CI checks (`check-format`, `check-pr`, `check-push`, `stamp-preset`) | Versioning (ADR 0017) | Issue #204 | Claude Code |
| `.github/workflows/release.yml` | itch.io releases | CI/CD pipelines | Backlog issue 40 | Claude Code |
| `.github/workflows/visual.yml` | Visual regression screenshots | CI/CD pipelines | Backlog issue 42 | Claude Code |

Git does not store empty folders, so the skeleton places an empty `.gitkeep` file in each folder that has no content yet.

The files of the AI team (backlog B43) are listed in AI team → Files that make up the team.

### Outside the repository (your machine only)

| Path or setting | Purpose | Created in |
| --- | --- | --- |
| `C:\Tools\Godot\godot.exe`, `godot_console.exe` | Pinned Godot editor | Windows setup, Step 5 |
| `%APPDATA%\Godot\export_templates\` | Export templates for local builds | Windows setup, Step 5 |
| User `Path` entries for Godot, Blender and Claude Code | Command line access | Windows setup, Steps 5, 6 and 9 |
| `$HOME\env-check.txt` | Tool versions for the first issue | Windows setup, Step 11 |
| `C:\Dev\cozy-aquarium\` | Local clone of the repository | GitHub repository setup, step 1 |

### Changing these files later

After creation, every file changes only through an issue and a pull request. `CLAUDE.md`, the CI workflows and the pinned Godot version change only when an issue explicitly asks for it, as `CLAUDE.md` itself states.

## Day-to-day workflow

Every change follows the same path, run by the orchestrator and its agents; you appear only at the start, at the gates you chose, and at the release.

&#91;embedded content: issue lifecycle with the AI team · 8 steps, one rework loop\]

A rejected review or a failed CI run sends the work back to the implementer (developer or technical artist) on the same branch, and the fix gets a new review. Pull requests that need you (`needs:owner`) wait on develop until you add `owner-approved`; everything else merges automatically.

### A typical session

1. Open the Claude Desktop app → **Code** → Local → `C:\Dev\cozy-aquarium`.
2. Tell the orchestrator what you want: *"Continue with the board"*, *"Refine the feeding story"*, or a new idea or bug in your own words.
3. The orchestrator runs the requirements and delivery flows and reports: issue started, BA decisions digest, pull request merged.
4. When notified, answer in the session or on the GitHub issue, or add `owner-approved` to a gated pull request.
5. Play the latest `develop-latest` build from the Releases page whenever you like, and tell the orchestrator about anything you notice; it files the bugs.
6. When a milestone feels done, ask the orchestrator for a release pull request from `develop` to `main`, add `owner-approved`, and merge it.

### Habits that keep AI output good

- Let the orchestrator keep one issue per flow; each agent starts with a fresh context, so old work does not leak in.
- When the same mistake repeats, ask the orchestrator to propose a `CLAUDE.md` rule; that pull request is gated, so you see it.
- Report every bug through the orchestrator, never as a quick fix in chat, so it becomes a tracked issue with steps to reproduce.
- Once a week, ask for a backlog review by the BA agents: duplicates, gaps, outdated stories.
- Before each milestone, ask for an architecture drift check by the architect agent.
- On the Pro plan, watch the usage limits; if the team keeps hitting them, consider the Max plan.

## Initial backlog

The first backlog has 10 epics and 42 items across four milestones; M1 "First playable" is the first build worth showing anyone: one furnished tank, a working camera, placing decorations, and three species swimming.

| Milestone | Goal | Exit criterion |
| --- | --- | --- |
| M0 Foundation | Everything runs end to end with no gameplay | An empty scene builds in CI, tests run, language switches, a save file round-trips |
| M1 First playable (v0.1) | The core cozy loop in one tank | You can arrange a tank, add 3 species, orbit the camera, save and reload |
| M2 Content and photo mode (v0.2) | Variety and sharing | 15 species, 10 plants, 15 decorations, photo mode with underwater shots |
| M3 Release 1.0 | Ready for itch.io | Audio, performance target met, Hungarian complete, release pipeline live |

The AI BA turns each row into a full issue (story, acceptance criteria, out of scope, test notes) before it moves to Ready. Sizes are estimates for planning; anything that turns out L is split.

| ID | Item | Epic | Milestone | Type | Size | Priority |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Verify development environment and record versions | E0 Foundation | M0 | chore | S | P0 |
| 2 | Repository skeleton, config files, CLAUDE.md, empty Godot project | E0 Foundation | M0 | chore | S | P0 |
| 3 | CI: lint, headless tests, Windows build artifact | E0 Foundation | M0 | chore | M | P0 |
| 4 | GdUnit4 installed with a first passing test | E0 Foundation | M0 | test | S | P0 |
| 5 | Aquarium model, command framework with undo/redo, EventBus | E0 Foundation | M0 | feature | M | P0 |
| 6 | Save and load model as UTF-8 JSON with format version | E0 Foundation | M0 | feature | M | P0 |
| 7 | Localization pipeline: keys, en.po, hu.po, language setting, live switch | E0 Foundation | M0 | feature | M | P0 |
| 8 | Font stack with Noto fallbacks and glyph test scene (bundled CJK deferred to #78) | E0 Foundation | M0 | feature | S | P0 |
| 9 | Settings system (language, audio, graphics, controls) | E0 Foundation | M0 | feature | S | P1 |
| 10 | Blender pipeline proof: one generated fish exported and imported | E0 Foundation | M0 | asset | M | P0 |
| 11 | Cozy room corner with cabinet and medium tank | E1 Tank and room | M1 | feature | M | P0 |
| 12a | Water and glass shading: water volume, surface, glass, in-tank fog, depth tint, meniscus (#23) | E1 Tank and room | M1 | feature | M | P0 |
| 12b | Basic caustics, depends on 12a (#126) | E1 Tank and room | M1 | feature | S to M | P0 |
| 13 | Choose tank size: small, medium, large | E1 Tank and room | M1 | feature | S | P1 |
| 14 | Orbit camera with elevation limits and cabinet floor | E2 Camera | M1 | feature | M | P0 |
| 15 | Camera zoom, pan, collision, reset to front view | E2 Camera | M1 | feature | M | P0 |
| 16 | Automated camera limit tests | E2 Camera | M1 | test | S | P0 |
| 17 | Substrate types with colour selection (sand, gravel, pebbles, black sand, coloured gravel) | E3 Substrate | M1 | feature | M | P0 |
| 18 | Sculpt substrate slopes | E3 Substrate | M2 | feature | M | P2 |
| 19 | Catalog browser UI (categories, thumbnails, search) | E4 Placement | M1 | feature | M | P0 |
| 20 | Place, move and rotate items with ghost preview and rotation steps | E4 Placement | M1 | feature | L (owner waiver of the split rule, #31) | P0 |
| 21 | Delete and recolour items; undo/redo in UI | E4 Placement | M1 | feature | M | P0 |
| 22 | Placement validity: overlap and tank bounds | E4 Placement | M1 | feature | M | P1 |
| 23 | Fish catalog with 3 species and swim shader | E5 Fish | M1 | feature | M | P0 |
| 24 | Fish behaviour: schooling, depth zones, obstacle avoidance | E5 Fish | M1 | feature | M | P0 |
| 25 | Add and remove fish UI with species info card | E5 Fish | M1 | feature | S | P0 |
| 26 | Feeding: drop food, fish seek it | E5 Fish | M2 | feature | M | P1 |
| 27 | Main menu, save slots, autosave | E6 Saves and menus | M1 | feature | M | P0 |
| 28 | M1 manual playtest checklist and run | E6 Saves and menus | M1 | test | S | P0 |
| 29 | Parametric fish generator: 15 species with real Mode 2 data | E7 Content | M2 | asset | L (split per 4 species) | P0 |
| 30 | Plant generator: 10 plants with sway shader | E7 Content | M2 | asset | M | P0 |
| 31 | Decorations: 15 rocks, wood and ornaments | E7 Content | M2 | asset | M | P0 |
| 32 | Superseded by 17: Five substrate types (sand, gravel, pebbles, black sand, coloured gravel) | E7 Content | M1 (in 17) | asset | S | P1 |
| 33 | Photo mode: free camera, hide UI, save PNG | E8 Photo mode | M2 | feature | M | P1 |
| 34 | Photo mode: enter tank from the top, underwater effect | E8 Photo mode | M2 | feature | M | P1 |
| 35 | Photo tools: pause fish, depth of field, filters, frame overlay | E8 Photo mode | M2 | feature | M | P2 |
| 36 | Photo mode collision tests | E8 Photo mode | M2 | test | S | P1 |
| 37 | Ambient audio and music with volume settings | E9 Polish and release | M3 | feature | M | P1 |
| 38 | Performance pass: 60 fish, 100 items, 60 FPS | E9 Polish and release | M3 | test | M | P0 |
| 39 | Pseudo-localization and Hungarian review pass | E9 Polish and release | M3 | test | S | P0 |
| 40 | Release workflow to itch.io (Windows, Linux, macOS) | E9 Polish and release | M3 | chore | M | P0 |
| 41 | itch.io page: description, screenshots from photo mode | E9 Polish and release | M3 | chore | S | P1 |
| 42 | Visual regression screenshots in CI | E9 Polish and release | M3 | chore | M | P2 |

Added after the initial backlog: **B43, AI team setup** (epic E0 Foundation, milestone M0, type chore, size M, priority P0): the agents, hook, settings, Orchestrator section of `CLAUDE.md`, `develop` branch, rulesets and the four workflows described in the AI team chapter.

Once the repository exists, Claude Code can create all of these as issues, sub-issues and milestones with `gh` in one session, from this table.

## Risks, open questions and next steps

The biggest risks are visual quality and AI drift, both handled by early proofs and strict review; the next step is installing the environment and running issues 1 and 2.

### Risks

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Generated fish and plants look crude | High: the cozy feel depends on looks | Issue 10 proves the Blender pipeline early; CC0 packs and a human artist remain fallbacks |
| AI code drifts from the architecture over time | High: harder changes, more bugs | `CLAUDE.md` rules, small issues, AI review on every pull request, your playtest before merge |
| Water and underwater rendering is hard to get right | Medium | Start simple (tint, fog, caustics); improve in later issues; escalate shader work to Opus 5.6 |
| Claude plan usage limits slow down work | Medium | Sonnet 5.6 for routine work, Opus 5.6 only where it pays off; batch small chores for Haiku 5.5 |
| GDScript has less AI training data than C# | Low to medium | Static typing, linting and tests catch mistakes early |
| Godot updates break the project | Low | Pinned version; upgrades only through an ADR and a full test run |
| Asset license mistakes | Medium for a public release | License log enforced by CI |
| CJK fonts make the download large (applies to #78; B08 ships no CJK font) | Low for PC | Decided in #78 (compressed fonts or on-demand download); font pull requests report font and build size |

### Open questions for the product owner

- [x] Confirm or change the "Proposed" decisions D3 and D13–D18. Decided: D3, D6 and D13–D18 confirmed, with details in the decisions table.
- [x] Public or private repository at the start? Decided: public (D19).
- [x] Should fish have names and personalities in Mode 1, or only species? Decided (D20): personality is based on the species, with an individual variation for every fish; every fish has a name, and the player can choose whether names are shown. Details later.
- [x] Any reference games or pictures that capture the look you want? No reference for now.
- [x] Target date for M1 First playable? Decided (D21): no target dates; milestones are done when they are ready.

### Next steps

1. Let Claude Code build the AI team (backlog B43) with the setup prompt.
2. Review the setup pull request and merge it into `main`.
3. Check the rulesets and repository settings against "Branch protection: main and develop".
4. From then on, talk to the orchestrator: start with the vision and glossary, drafted by the BA agents.
5. Continue milestone M0 with the next Ready issue.
