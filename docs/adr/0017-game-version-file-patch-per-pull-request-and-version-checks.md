# ADR 0017: Game version: version.cfg, PATCH per pull request and playtest, CI version checks

- Status: Accepted (pull request for #204; gated by `needs:owner`)
- Date: 2026-12-20
- Decision log reference: adds row D22 (Versioning) to the decisions table in docs/architecture.md;
  changes no existing row. D3 and D19 are the guards.
- Issue: #204 (versioning). Related: #38 (start screen; the version label moves there), #51
  (release workflow; owns the GitHub Release, unchanged by this ADR). Same scheme in Headquarters
  (#98) and Don't Give Up (#130).

## Context

The owner wants every project to carry a version number (owner answers on #204, Q1-Q4 all "a",
then round 2: Q1 a, Q2 custom). PATCH must rise with every pull request into develop and again for
every build the owner is asked to playtest, so two previews never show the same number. The owner
playtests a local worktree of the pushed pull request branch, not a CI build, so the number has to
be in the branch before the playtest request. Agents never commit to main, CI never writes code,
and `game/project.godot` is an owner-gate path, so a version kept there would put every pull
request behind `owner-approved`.

## Decision

1. **Source of truth.** `game/version.cfg`, a Godot ConfigFile, UTF-8, LF, exactly one value:

   ```
   ; Game version (ADR 0017). Raise it only with tools/scripts/game_version.py.
   [version]
   number="0.0.1"
   ```

   The value is a quoted string `MAJOR.MINOR.PATCH`, each part `0` or a number without a leading
   zero (`^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$`). Anything else (missing file,
   section or key, unquoted value, `1.2`, `01.2.3`, `1.2.3-beta`) is invalid. Comparison is per
   part, as integers. `game/project.godot` gets no `config/version`; the file is not an owner-gate
   path, and the #80 settings check is unchanged.

2. **Readers.** The game reads the file through `GameVersion` (`game/systems/game_version.gd`,
   static, no Node, no autoload) and treats an invalid value as "no version": the label is hidden,
   never empty or wrong. CI and the helper read it through `tools/scripts/game_version.py`. Both
   readers apply the same pattern; the tests pin the same cases on both sides. The export ships
   the file through `include_filter` (it is not a resource).

3. **Who writes it.** Only the implementer, with `py tools/scripts/game_version.py`, in the last
   commit of a hand-over, and pushed before the owner is asked to test:
   - `bump`: sets the highest number in use plus one PATCH. Not idempotent on purpose.
   - `repair`: keeps the value when it is above develop's and equal to no other open pull request's
     version; otherwise behaves like `bump`. Idempotent.
   A release-prep pull request sets `0.<n>.0` by hand (milestone M<n>); the checks below still
   apply. CI and the orchestrator never write the file.

4. **Highest number in use** is the maximum of: develop's version (missing counts as 0.0.0), the
   version on the head of every open pull request into develop, the head of every closed-unmerged
   pull request into develop closed on or after 2026-12-20, and every version in a pull request
   comment whose first line is exactly `Playtest version: X.Y.Z` and whose author association is
   OWNER, MEMBER or COLLABORATOR (bots and other accounts are ignored, so a stray comment cannot
   raise or claim numbers). Heads are read as `refs/pull/<n>/head`, so forks and closed pull
   requests are covered.

5. **Guarantee.** No number named in a trusted `Playtest version:` comment, and no number on a
   pushed pull request head at the time of a `bump`, is given out again by the helper. A number
   that lived only in an unpushed or force-pushed-away commit, or on a closed pull request that had
   no playtest and whose head no longer shows it, is not covered; it was never shown to the owner.

6. **CI checks**, as steps of the existing required `lint` job in `.github/workflows/ci.yml`, so
   they block a merge without a new required-check setting:
   - format check on every run;
   - on pull requests into develop: the version must be strictly above develop's current version
     (read live from the API, not from the merge base, so a re-run sees a moved develop) and equal
     to no other open pull request's version (symmetric: the check fails on whichever pull request
     is pushed, naming the other one). No exemption for any pull request into develop;
   - on pushes to develop (backstop): the version must be strictly above the previous develop
     commit's (`github.event.before`; missing counts as 0.0.0). A red backstop also stops that
     commit's `develop-latest` pre-release, which is wanted: a build with a reused number is not
     published.
   Pull requests into main are not checked against develop.

7. **Freshness at merge.** A green check goes stale when another pull request merges first. The
   mechanism is the ruleset option "Require branches to be up to date before merging" on the
   develop ruleset (owner setting): a pull request behind develop cannot merge until it is
   updated, and the update re-runs the check. Until the owner sets it, the push backstop detects a
   stale merge after the fact.

8. **Windows file and product version.** CI writes `X.Y.Z.0` into the runner's copy of
   `game/export_presets.cfg` (`application/modify_resources=true`, `application/file_version`,
   `application/product_version`) before the export, with `game_version.py stamp-preset`. The
   committed preset keeps empty values, so local exports carry no file version.

9. **Tags.** Format `vX.Y.Z` on the main merge commit of a milestone release, annotated, created
   by the orchestrator with the owner's credential after the owner merged the release pull
   request; only that tag ref is pushed, never moved or deleted. Tags not matching the format
   (`develop-latest`) are ignored by every reader. A tag pushed with the owner's credential, unlike
   one pushed with `GITHUB_TOKEN`, starts tag-triggered workflows, so #51's `release.yml` can run
   on it unchanged.

## Alternatives considered

- `config/version` in `game/project.godot`: Godot's own field and the export default, but every
  pull request would be owner-gated (owner Q1 b and c, rejected).
- CI or a bot raising the number: the owner tests the pushed branch before CI matters, and CI must
  not write code (BA decision).
- A separate required `version` job: clearer check name and tests are not skipped on a version
  failure, but it does not block anything until the owner adds it to the required checks.
  Rejected in favour of the existing `lint` job; a version failure skips the later jobs, which is
  acceptable because `repair` is one command.
- Re-running the checks of open pull requests on every push to develop (no setting needed): needs
  `actions: write`, re-runs the whole CI chain of every open pull request, and still leaves a race
  between the push and the re-run. Rejected; the up-to-date setting has no race.
- A tag workflow creating `vX.Y.Z` and a GitHub Release on push to main: dropped by the owner
  (round 2, Q2); the GitHub Release stays with #51.

## Consequences

- Every pull request into develop, chores and hand-made ones included, carries a `game/version.cfg`
  change; two pull requests open at once conflict on that line by design and are repaired with
  `repair`.
- With the up-to-date setting, every open pull request must be updated from develop after another
  merges; with one issue at a time this is rare.
- A version-only `repair` is not a playtest round; the merged number can differ from the one the
  owner tested.
- `git tag` is not in the allow list of `.claude/settings.json`, so the orchestrator's tag command
  asks the owner once per release; the tag push itself (`git push origin refs/tags/vX.Y.Z`) is
  allowed and matches no deny rule, and no ruleset targets tags.
- Headquarters reads `game/version.cfg` (section `version`, key `number`) and the `vX.Y.Z` tags.
