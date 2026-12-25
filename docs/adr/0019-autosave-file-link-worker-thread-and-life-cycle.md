# ADR 0019: Autosave file, link, worker thread and life cycle

- Status: Accepted (pull request for #215; gated by `needs:owner`)
- Date: 2026-12-25
- Decision log reference: none (no row in the decisions table changes); implements the autosave of
  D17
- Issue: #215 (autosave). Used by #223 (main menu), #227 (thumbnails) and #49 (performance). Shared
  words and rules: #38. Builds on ADR 0018.

## Context

One autosave protects unsaved work. It must never replace a manual slot, never give up work without
a question, and remember its manual slot across restarts outside the save JSON. A frame may take at
most 33 ms while it runs, also when the tick writes nothing.

Measured in Godot 4.7.2 (headless, Ryzen 7 5700X, 60 fish and 100 items, 34 KB; range of the
medians and highest value over four runs, the last row over two):

| Step | Median | Highest |
| --- | --- | --- |
| Encode | 15 to 19 ms | 23 ms |
| Content hash (encode and SHA-256) | 15 to 20 ms | 27 ms |
| `SaveStore.save` (encode and write) | 23 to 31 ms | 39 ms |
| Write of the file alone | 7 to 9 ms | 11 ms |
| Full decode of a slot file | 19 to 29 ms | 35 ms |
| SHA-256 of a slot file | 0.4 to 0.6 ms | 0.8 ms |
| Snapshot of the model | 0.2 to 0.5 ms | 0.7 ms |
| Whole tick on a worker thread | 59 to 77 ms | 83 ms |

On the main thread a writing tick would take 60 to 80 ms. A tick that writes nothing would take up
to 28 ms, and more than 33 ms when the own slot file has to be decoded. With the work on a worker
thread, starting it cost the main thread at most 0.6 ms, and no frame of the main scene (60 swimming
fish, no items in the scene, no rendering) was longer than 16 ms.

## Decision

1. **One file, in the save folder.** `autosave.json`, an ordinary save file. It is listed, loaded
   and deleted like a slot, and `SaveSlotInfo.is_autosave` marks it. It never is an own slot.
2. **The link is a sidecar file.** `autosave.link` (Godot `ConfigFile`, section `[autosave]`) holds
   `slot`, the file name of the manual slot, and `sha256`, the hash of the `autosave.json` it
   belongs to. It is written after the autosave. A link counts only when the hash fits and `slot`
   is a plain `*.json` file name; otherwise there is no link and Save makes a new slot. A crash
   between the two writes can therefore cost an extra slot but never overwrite the wrong one.
   Delete order: `.tmp` files, link, `.json` last (ADR 0018 rule 3).
3. **Life cycle.** The session knows what the file holds:
   - `NONE`: nothing the game must protect or delete (no file, or a damaged or newer one);
   - `HOLDS_OPEN`: work of the open aquarium;
   - `LEFTOVER`: a file that loads, left from an earlier run, and the player has not answered yet.
     Nothing writes over it;
   - `GIVEN_UP`: to be deleted, but the delete failed. It may be overwritten, and the delete is
     tried again at the next tick or on leaving.

   It is deleted after a successful save, after another aquarium is in place, when the player
   gives the leftover up, and when a tick or leaving finds the aquarium saved again. Closing the
   window with unsaved work keeps it. A file of a newer game version is never deleted or written
   over by the game; only the player's Delete removes it.
4. **The whole tick runs on `WorkerThreadPool`.** The main thread copies the model
   (`AquariumModel.reset_from` into a fresh one) and starts an `AutosaveJob`. The job judges
   unsaved, checks for a newer file, writes or deletes, and leaves one outcome. The main thread
   polls and never waits for it in a frame. Off the main thread the job may use the snapshot,
   `SaveCodec`, `SaveStore`, `SaveSlots` and file access. It may not touch the live model, the
   history, Nodes, the EventBus, `tr()` or resources.
5. **One user at a time.** While a job runs it alone uses the codec, the store, the slots and the
   save folder. The codec has shared state (`SaveCodec._failure`, `DecimalDouble._pow5_cache`) and
   the list renames `.tmp` files, so two users at once are unsafe. Every session call that needs
   them (save, copy, load, delete, list, unsaved, question, leave) first waits for the job and
   applies its outcome. Edits do not wait: the job has its own copy, and the next tick saves them.
   One piece of the codec is also used outside saving: the main thread formats numbers with
   `DecimalDouble`, so its cache is behind a mutex.
6. **The timer is a Node with a step function.** `Autosaver` counts frame time, holds the only
   `INTERVAL_S` and exposes `step(delta_s)` (ADR 0008 rule 6). A due tick that cannot start
   (command, load, unanswered leftover) stays due.
7. **The recovery question belongs to opening an aquarium.** `question_for_load()` answers
   `RECOVER` for any aquarium other than the autosave while there is a leftover. Asking at game
   start is one switch in `main.gd` (`recovery_at_start`) that #223 removes. The start version has
   no Cancel, and Esc is swallowed without effect: an exception to "one Esc is one step" (ADR 0008
   rule 19).

## Alternatives considered

- **Spread the work over frames.** The encoder, the reader check and the writer would all need to
  become resumable, and a slow PC would still miss the limit in the largest step.
- **Skip the check while the undo history did not change.** Misses an own file changed from
  outside, and does nothing for a tick that writes.
- **The link in `settings.cfg` or a session file.** It would outlive the autosave it belongs to.
- **The link inside the save JSON.** Needs a format version and is excluded by #215 B4.
- **Cancel the running job instead of waiting.** Saves at most about 80 ms, only when the player
  saves, loads or opens the list in that moment, and adds a half-done state.

## Consequences

- A player action that needs the save folder during a running autosave waits for it, about 60 to
  80 ms for a full tank. Save alone already costs 40 to 50 ms, as before.
- New code that reads or writes saves goes through `AquariumSession`.
- #227 adds its picture to the files of the autosave slot; the picture is taken on the main thread.
- #49 verifies the frame limit with rendering.
