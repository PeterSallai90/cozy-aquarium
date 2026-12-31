# ADR 0019: Autosave file, link, worker thread and life cycle

- Status: Accepted (pull request for #215; gated by `needs:owner`)
- Date: 2026-12-25; Amendment 1 (#241): 2026-12-30; Amendment 2 (#227): 2026-12-31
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
   - `NONE`: the session knows of nothing to protect or delete (no file, a damaged, newer or
     unreadable one);
   - `HOLDS_OPEN`: work of the open aquarium;
   - `LEFTOVER`: a file that loads and that this session neither wrote nor opened, and the player
     has not answered yet. Nothing writes over it;
   - `GIVEN_UP`: to be deleted, but the delete failed. It may be overwritten, and the delete is
     tried again at the next tick or on leaving.

   It is deleted after a successful save, after another aquarium is in place, when the player
   gives the leftover up, and when a tick or leaving finds the aquarium saved again. Closing the
   window with unsaved work keeps it. A file of a newer game version is never deleted or written
   over by the game; only the player's Delete removes it.

   **Unreadable is not gone.** A file that exists but cannot be read (a virus scanner or backup
   tool holds it) proves nothing. `NOT_FOUND` counts as gone only when nothing exists at the path.
   The game itself never writes over or deletes an unreadable autosave, whatever the state, and
   being unreadable never ends `LEFTOVER`. There is no fifth state: the file is looked at again
   whenever it matters.

   **An unknown file is a leftover.** The game writes over an autosave that loads only in
   `HOLDS_OPEN` or `GIVEN_UP`. In `NONE`, a lone `.tmp` that loads is renamed first, and an
   `autosave.json` that loads turns the state into `LEFTOVER`. This is checked at session start,
   by a tick with unsaved work and by `question_for_load()`.

   | Moment | Unreadable file |
   | --- | --- |
   | Session start | State `NONE`, no question; found later as an unknown file |
   | Tick, unsaved work | Nothing written, outcome `FAILED`, state unchanged |
   | Tick or leaving, saved again | The delete fails: `GIVEN_UP`, tried again |
   | Open the autosave | The load fails with its error, state stays `LEFTOVER` |
   | Go on without it | The player's answer counts: the delete fails, `GIVEN_UP`, player told |
   | The player's Delete | Error shown, state unchanged; gone if the system does delete it |
   | Leaving with a leftover or in `NONE` | File untouched |

4. **The whole tick runs on `WorkerThreadPool`.** The main thread copies the model
   (`AquariumModel.reset_from` into a fresh one) and starts an `AutosaveJob`. The job judges
   unsaved, checks the file, writes or deletes, and leaves one outcome. With unsaved work it reports
   `FAILED` when it may not write because of a leftover or an unreadable file, so the player is
   told at every interval (`save.status.autosave_failed`). With a leftover and a saved aquarium it
   does nothing. The main thread polls and never waits for it in a frame. Off the main thread the
   job may use the snapshot, `SaveCodec`, `SaveStore`, `SaveSlots` and file access. It may not touch
   the live model, the history, Nodes, the EventBus, `tr()` or resources.
5. **One user at a time.** While a job runs it alone uses the codec, the store, the slots and the
   save folder. The codec has shared state (`SaveCodec._failure`, `DecimalDouble._pow5_cache`) and
   the list renames `.tmp` files, so two users at once are unsafe. Every session call that needs
   them (save, copy, load, delete, list, unsaved, question, leave) first waits for the job and
   applies its outcome. Edits do not wait: the job has its own copy, and the next tick saves them.
   One piece of the codec is also used outside saving: the main thread formats numbers with
   `DecimalDouble`, so its cache is behind a mutex.
6. **The timer is a Node with a step function.** `Autosaver` counts frame time, holds the only
   `INTERVAL_S` and exposes `step(delta_s)` (ADR 0008 rule 6). A due tick that cannot start
   (command, load) stays due. An unanswered leftover does not hold a tick back: the tick runs,
   writes nothing and says so (rule 4).
7. **The recovery question belongs to opening an aquarium.** `question_for_load()` answers
   `RECOVER` for any aquarium other than the autosave while there is a leftover, also one found
   later in the run; a tick never opens a question. "Open the autosave" in that question asks the
   load question next when the open aquarium is unsaved. The usual load text ("your changes") is
   right for the autosave only in `HOLDS_OPEN`; otherwise an aquarium without an own slot that
   loads gets the "no save" text. Asking at game start is one switch in `main.gd`
   (`recovery_at_start`) that #223 removes. The start version has no Cancel; when Open fails because
   the file is unreadable, the question stays open with the error. Esc is swallowed without effect:
   an exception to "one Esc is one step" (ADR 0008 rule 19).

## Alternatives considered

- **Spread the work over frames.** The encoder, the reader check and the writer would all need to
  become resumable, and a slow PC would still miss the limit in the largest step.
- **Skip the check while the undo history did not change.** Misses an own file changed from
  outside, and does nothing for a tick that writes.
- **The link in `settings.cfg` or a session file.** It would outlive the autosave it belongs to.
- **The link inside the save JSON.** Needs a format version and is excluded by #215 B4.
- **Cancel the running job instead of waiting.** Saves at most about 80 ms, only when the player
  saves, loads or opens the list in that moment, and adds a half-done state.
- **A fifth state for an unreadable file.** It would have to be left again at every one of the
  moments above; looking again gives the same result.
- **Hold ticks back while a leftover is unanswered.** The player would work on without an autosave
  and without being told.

## Consequences

- A leftover found only during play stops the autosave until the player answers, deletes it or
  opens it. The player is told at every interval and can save by hand.
- Checked in Godot 4.7.2 on Windows with an exclusive lock: `FileAccess.file_exists` stays true,
  reading gives `NOT_FOUND`, and both the safe write and the delete fail and leave the file intact.

- A player action that needs the save folder during a running autosave waits for it, about 60 to
  80 ms for a full tank. Save alone already costs 40 to 50 ms, as before.
- New code that reads or writes saves goes through `AquariumSession`.
- #227 adds its picture to the files of the autosave slot; the picture is taken on the main thread.
- #49 verifies the frame limit with rendering.

## Amendment 1 (#241, replacing a slot)

- Status: Accepted (pull request for #241; gated by `needs:owner`). Rules 1 to 7 stay in force,
  with one change to rule 2: where there is no link, Save opens the slot picker instead of making a
  new slot.
- Date: 2026-12-30

### Context

With #241 a slot can get the content of another aquarium. An autosave left from an earlier run may
be linked to that slot. Opening it later and pressing Save would write over the new content without
a question.

### Decision

8. **The link goes before the slot is replaced.** Before `AquariumSession.save_to()` writes a slot
   that is not the own slot, `SaveSlots.unlink()` removes `autosave.link` if it names that slot.
   - The hash in the link is not checked. While the autosave is unreadable the hash cannot match,
     but the link would count again as soon as the file can be read.
   - When the link cannot be removed or read, the slot is not written and the save fails with
     `WRITE_FAILED`.
   - The autosave itself stays.

### Alternatives considered

- **Remove the link after the write.** A crash or a failed delete between the two would leave the
  wrong link in place. With the link removed first, the worst case is that the player is asked for
  a slot once more.

### Consequences

- When the write fails after the link was removed, the autosave has lost its slot. Its work is
  safe, and Save asks where to put it.

## Amendment 2 (#227, the picture of the autosave)

- Status: Accepted (pull request for #227; gated by `needs:owner`). Rules 1 to 8 stay in force, with
  additions to rules 2 and 4.
- Date: 2026-12-31

### Context

Measured in Godot 4.7.2 (Ryzen 7 5700X, RX 6800 XT, main scene at 1920x1080, full screen, 60 FPS cap,
9 items and 12 fish, 120 runs each):

| Picture | Frame it is taken in, 90 % below | Longest frame |
| --- | --- | --- |
| None | 16.7 ms | 16.9 ms |
| Read back at once | 18.6 ms | 31.6 ms |
| Read back without waiting | 16.7 ms | 17.1 ms |

Reading back at once leaves almost nothing of the 33 ms, on a fast PC with a nearly empty tank. In a
window without a frame cap the frames of this PC pass 33 ms now and then without any picture, so
those runs say nothing about the limit.

### Decision

9. **Asked for on the main thread, written on the worker.** `AquariumSession.start_autosave()`
   copies the model and asks for the picture in the same frame, so both show the same moment. The
   `AutosaveJob` starts when the picture is there, about two frames later, then scales, encodes and
   writes it after the autosave and its link. It may use this one `Image`, which nobody else holds;
   other resources stay forbidden (rule 4).
   - `PictureTaker.request(done)` draws the picture with the next normal frame and reads it with
     `RenderingDevice.texture_get_data_async`. It returns false when it cannot, for example while
     the window is minimised.
   - The tick counts as running from the request on. The answer is only stored; the next poll starts
     the job.
   - The picture is taken at once (ADR 0018 rule 20) when the request returns false, answers without
     a picture or has not answered after about 30 polls, and when a player action has to end the tick
     (rule 5) and no picture is stored yet. An answer that comes after that is ignored, also one that
     comes while the picture is being taken.
   - A picture that is stored but not polled yet is used, whatever ends the tick.
   - `shutdown()` never draws: it writes the autosave with the stored picture, or without one. Closing
     the window calls `leave()` first, which ends the tick as a player action does.
   - Exception to "the same moment": a picture taken at once for a waiting tick is newer than the
     model copy, by about 30 polls at most. It can show a change that this autosave does not hold.
     The next autosave or save corrects it.
   - A request never outlives the next blocking picture. `PictureTaker.take()` first drops a pending
     request, whose `done` is then never called, so after one fallback the next tick asks again.
     While the window is minimised every tick uses `take()`; no frame is shown then.
   - A `PictureTaker` that leaves the tree drops its request too and calls nothing.
   - No picture is taken when the tick cannot start or while a leftover is unanswered, because then
     nothing is written.
   - A tick that finds the aquarium saved has taken its picture for nothing. Only the worker knows
     whether the aquarium is unsaved, and a picture taken after it has finished could show later
     changes.
   - A picture that could not be written does not change the outcome of the tick.
   Checked in Godot 4.7.2: a request whose window is minimised, before or after its draw, stays open
   until the next `force_draw` with a blocking readback. That call finishes it before it returns.
   Freeing the node or quitting with a request open prints no engine error.
10. **Delete order.** `.tmp` of the save, picture files, link, `.json` last (ADR 0018 rule 19).

### Consequences

- Asking for the picture costs the main thread about 0.1 ms. The game draws one small picture more in
  that frame.
- The autosave file is written about two frames later than before.
- #49 verifies the frame limit on a mid-range PC and with 60 fish and 100 items together.
