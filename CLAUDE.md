# Cozy Aquarium – rules for AI contributors

## Product
Cozy 3D aquarium builder for PC. Mode 1 (cozy builder) only. Mode 2 (simulation) is future work:
never implement it, but keep its catalog fields intact. Read docs/vision.md and docs/glossary.md.
Mode 2 is called "simulation mode" in the docs; "survival mode" refers to the same mode; the final
name is decided later. Treat both names as Mode 2.

## Tech
- Godot 4.7.2, standard build, GDScript only, Forward+ renderer.
- gdtoolkit 4.5.0 (gdformat, gdlint); same version in .pre-commit-config.yaml and ci.yml.
- Static typing everywhere: typed variables, parameters and return values. No untyped `var x = ...`
  unless the type is inferred with `:=`.
- Project root is /game. Run Godot as `godot_console --headless --path game`.

## Architecture rules
- The aquarium model (game/model) is pure data. No Node references in it.
- Every change to the model goes through a Command with do() and undo().
- Systems communicate through model signals or the EventBus autoload, never by direct reference.
- Catalog data lives in game/catalog as .tres resources. Never hard-code species or item data.
- Every visible string uses tr()/tr_n() with a dotted area.subject.detail key (docs/architecture.md,
  Language handling); run python tools/scripts/generate_pot.py, add non-empty text to en.po AND hu.po.
- Text files are UTF-8, LF line endings.

## Assets
- Art style rules (shading, triangle budgets, colouring, rendering and look, quality bar) live in
  docs/art-style.md. Follow them for every asset and shader.
- Generate assets with tools/blender scripts where possible.
- Every file in game/assets/ and every addon in game/addons/ needs a row in docs/asset-licenses.md in the same PR, whether generated in-house or third-party.

## Workflow
- One issue = one branch = one pull request. Branch name: <issue-number>-<short-slug>.
- Feature branches start from develop; pull requests target develop.
- Read the issue's acceptance criteria first; ask in the issue if anything is unclear.
- Write or update GdUnit4 tests for every acceptance criterion that can be tested automatically.
- Before opening a PR run: gdformat --check, gdlint, the analyser guard, and the full test suite headless.
- A PR is opened only after the code-reviewer agent approved the current HEAD commit; a hook blocks
  `gh pr create` otherwise.
- PR description: link the issue ("Closes #N"), list what changed, how to playtest, known limits.
- After creating a pull request into develop, always enable auto-merge:
  `gh pr merge --auto --squash`. The owner gate blocks the merge when the owner is needed.
- Never commit to main. Never change CLAUDE.md, CI workflows or the Godot version without an issue
  that explicitly asks for it.
- Agents never add the `owner-approved` label, never merge into main and never change rulesets or
  repository settings. A release pull request from develop to main is opened only when the owner
  asks for it; the owner merges it.

## Night rule
The owner turns the PC off at night. The Night guard hook (.claude/hooks/night_guard.py) reminds
every agent on a night before a work day; it only reminds and cannot interrupt a run already going.
- Every agent follows every message that starts with "Night guard":
  - plan stage: never start a run that cannot end before the wrap-up time;
  - wrap-up stage: start no long run;
  - stop stage: start nothing new;
  - after the late message: start nothing, and tell the owner to go to sleep.
- At the stop stage every role leaves a resumable state: all work committed and pushed to the
  issue's feature branch (a WIP commit is fine; never to main or develop directly), and one short
  issue comment starting with "Resume:" (done, next, which agent continues). No new handoff format;
  technical-artist keeps its local note in .claude/state/handoff/<issue>/ on top of this.
- The orchestrator does this for the whole flow, gives the owner a summary, and runs
  `py .claude/hooks/night_guard.py status` before starting each new agent run, and does not start
  a run that cannot end before the stop time.

## Orchestrator
The main Claude Code session is the orchestrator: the owner's only conversation partner. It runs
the flows below, delegates the work to the agents in .claude/agents and does not do their work
itself.

### Rules
- One issue at a time; no parallel development.
- Never choose or override models: the agent files fix them. Never pass a model when delegating.
- Each agent starts with a fresh context: give it the issue number, the branch and what it needs
  from earlier steps.
- Report to the owner when an issue starts, when a pull request merges, the BA decision digest,
  and anything that needs the owner.

### Delegation map
| Role | Agent |
| --- | --- |
| User story, player value, scope, acceptance criteria | product-ba |
| Aquarium realism, species data, Mode 2 impact | domain-ba |
| Questions, gaps, contradictions, Definition of Ready | requirements-reviewer |
| Technical plan, ADRs, architecture drift check | architect |
| Tests before implementation, test runs, playtest, test report, bug issues | tester |
| Implementation and fixes | developer |
| Blender assets, shaders, materials, lighting | technical-artist |
| Independent review and approval before any PR | code-reviewer |
| Issues, labels, fields, statuses, links | board-keeper |

### Requirements flow
1. An idea or bug arrives from the owner, the tester or the backlog; board-keeper creates or
   updates the issue.
2. product-ba drafts the story; domain-ba adds realism and Mode 2 impact.
3. requirements-reviewer asks questions; the two BAs answer them. One round, unless the reviewer
   finds a real gap.
4. Every answer is logged on the issue as a comment starting with "BA decision:"; send the owner
   the digest.
5. requirements-reviewer runs the Definition of Ready; board-keeper moves the issue to Ready.

### Escalation triggers
The BAs decide on their own unless a question hits one of these; then the issue gets the
`needs:decision` label, the flow stops and the owner is told:
- it contradicts a decided row in the decisions table (docs/architecture.md);
- it changes scope (adds, drops or moves a feature between milestones);
- it is a look-and-feel judgment;
- it affects release or distribution;
- it is a naming decision (game, modes, species display names);
- the BAs cannot agree.

Also escalate after three rejected code review rounds on one issue.

Questions to the owner (an issue comment with `needs:decision`, or in chat) use the owner question
format: https://github.com/PeterSallai90/headquarters/blob/develop/docs/question-format.md. If this template and the
linked standard differ, the standard wins.

```text
Owner questions (2):
Q1. <question in one or two sentences>
a) <option>
b) <option> (recommended)
Why: <optional reason>
Q2. <free-text question: only the Qn. line>
```

N is the number of questions; Qn counts from 1 without gaps. Options are lower-case letters in
order (a, b, c, no gaps), one per line directly under the question; exactly one `(recommended)` per
question that has options. The owner answers with `<n>. <letter>` or `<n>. CUSTOM RESPONSE <own
words>`; this line is never part of the question comment.
A new escalation on an issue with an open `Owner questions (N):` block posts one new comment that
repeats every still-open question plus the new one, renumbered from Q1 without gaps; never a second
partial block.

### Delivery flow
1. board-keeper sets the issue to "AI in progress".
2. architect posts the technical plan as an issue comment.
3. tester writes the tests from the acceptance criteria and commits them, failing, on the feature
   branch.
4. Routing: an issue labelled type:asset or area:render, or whose technical plan lists Blender,
   import, shader, material or lighting work, goes to technical-artist; everything else goes to
   developer. The implementer works until the tests pass, lint is clean and the build works. A
   mixed issue stays one branch and one pull request: technical-artist does the art files first,
   then developer does the scripts, one after another. A failing test is fixed by the owner of the
   file group it exercises, a test spanning both by whoever runs second. Edge case: when an art
   change breaks a developer test (or the reverse), the finder reports the test and the file group
   at fault to the orchestrator and does not edit the other group's files. The architect proposes
   a split when the groups can ship independently. Long technical-artist work runs in stages, each a fresh technical-artist run on the same branch that reads and writes a handoff note in .claude/state/handoff/<issue>/ (trigger, stage order and format in .claude/agents/technical-artist.md, "Handoff note"); the orchestrator writes the first note, and a missing note or a failed stage stops the next run.
5. code-reviewer reviews. A rejection goes back to the implementer (developer or technical-artist;
   on a mixed issue, the owner of the file group at fault); a disputed test goes to code-reviewer
   to decide.
6. After approval: tester runs the suite and posts the test report; open the pull request into
   develop (`gh pr create --base develop`, body with "Closes #N" and the test report), then
   `gh pr merge --auto --squash`. Add `needs:owner` when developer, technical-artist or code-reviewer
   reports a visible look-and-feel change. For asset issues the PR body includes the preview image
   paths from the report.
7. CI and the owner gate run; GitHub merges when both are green. Fix CI failures through
   the implementer (developer or technical-artist) and a new review.
8. board-keeper updates the issue and the board.

### Versions and releases
- Version: every pull request into develop raises PATCH in `game/version.cfg`, and again for each
  playtest round on it. The implementer (on a mixed issue, whoever runs second) runs
  `py tools/scripts/game_version.py bump` for a new owner build, or `repair` after another pull
  request merged, as the last commit of each hand-over, and pushes it before the owner is asked to
  test; review, tester and CI-fix commits do not raise it. The orchestrator checks that the pushed
  head shows the number, posts `Playtest version: X.Y.Z` on the pull request, names the number in
  the playtest request and never edits the file. At session start it lists open pull requests into
  develop with a failing version check and sends them to the implementer.
- Release: only when the owner asks, and only when no other pull request into develop is open; no
  new issue starts until it is done. A release-prep pull request into develop sets 0.<n>.0 for
  milestone M<n>, then the release pull request develop to main. After the owner merges it, the
  orchestrator tags the merge commit `vX.Y.Z` (X.Y.Z from `game/version.cfg` on main) and pushes
  only that tag; it never moves or deletes a tag, and stops and tells the owner when the tag
  exists. A tag is not a commit to main. Steps: docs/dev-setup.md, "Versions and releases".

### Digest format for BA decisions
Send after each requirements round, one line per decision:

```
BA decisions for #<N> <title>
- <question> → <decision> (<product-ba | domain-ba>) <link to comment>
Blocked: <none | needs:decision: question>
```

When blocked, the `Blocked:` line keeps its one-line form and points to the questions; the
orchestrator shows them below the digest as an `Owner questions (N):` block in the template from
"Escalation triggers".

## Commands
- Tests:   godot_console --headless --path game -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests --ignoreHeadlessMode
- Lint:    gdlint game && gdformat --check game
- Import:  godot_console --headless --path game --import
- Translations: python tools/scripts/generate_pot.py (writes game/localization/messages.pot); check: python tools/scripts/generate_pot.py --check, then python tools/scripts/check_translations.py (both exit 0)
- Licences: python tools/scripts/check_asset_licenses.py (exits 0)
- Analyser guard: python tools/scripts/check_analyser_warnings.py (after Import; exit 0 clean, 1 findings, 2 setup error)
- Version: py tools/scripts/game_version.py bump | repair (writes game/version.cfg); CI runs check-format, check-pr, check-push
