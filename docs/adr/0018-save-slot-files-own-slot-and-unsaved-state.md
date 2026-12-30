# ADR 0018: Save slot files, the own slot and the unsaved state

- Status: Accepted (pull request for #214; gated by `needs:owner`)
- Date: 2026-12-23; Amendment 1 (#215): 2026-12-25; Amendment 2 (#241): 2026-12-30
- Decision log reference: none (no row in the decisions table changes); implements the manual saves
  of D17
- Issue: #214 (save slots). Used by #215 (autosave), #223 (main menu), #227 (thumbnails) and #229
  (fish positions). Shared words and rules: #38.

## Context

`SaveStore` (#17) saves and loads one file at a given path. #214 adds slots the player sees. File
names and the folder are hard to change once players have saves, and four later issues build on
them. The game also needs to know which slot the open aquarium belongs to and whether it is
unsaved. `CommandHistory` has no revision, and its undo count is the same after "undo, then a
different change".

Measured in Godot 4.7.2 (headless, development PC) for a full tank (100 items, 60 fish, 34 KB):
encode about 25 ms, decode about 30 ms. On Windows a file that is open for reading cannot be
removed.

## Decision

1. **Folder and names.** Slots are files directly in `user://saves/`. A manual slot is
   `slot_<8 lowercase hex>.json` with a random id. The id is taken again while any entry in the
   folder starts with `slot_<id>.` (any case), so leftovers and later sidecar files count too. Names are
   never numbered: a freed number would be given to another aquarium, and a remembered link (#215)
   could then overwrite it. `autosave.json` is reserved for #215.
2. **What is a slot.** Every `*.json` file in the folder, whatever its name, readable or not. A
   lone `<name>.json.tmp` that decodes fully is renamed to `<name>.json` when the list is read;
   any other `.tmp` is left alone. Listing changes nothing else.
3. **Delete.** Every file of the slot is removed, the `.json` last, and the first failure stops
   it. An interrupted delete therefore leaves a loadable slot, never a `.tmp` that comes back.
4. **Reading the list.** A slot's name, date and error kind come from a full decode, because only
   that tells a damaged file from a good one. Results are kept in memory per file (size and
   modified time). There is no index file that could disagree with the saves.
5. **Own slot.** `AquariumSession` holds the file name of the own slot in memory. It changes only
   after a successful save or load, or a delete of that slot. It is not written into the save file.
6. **Unsaved is judged by content.** The session keeps a hash of the save text, encoded with a
   fixed `modified` stamp, from the last start, save or load, and compares it with the live model
   on demand. No baseline (after the own slot was deleted) means unsaved. Fish positions (#229)
   must stay out of this text.
7. **A newer file is never written over.** If the own slot now holds a newer `format_version`,
   Save makes a new slot, which becomes the own slot.
8. **After a load** the order is `model_reset`, `history_changed(false, false)`, then
   `EventBus.aquarium_opened`. Work that belongs to "another aquarium is open" and not to every
   model reset (the camera going to the front view) listens to the last one.

## Alternatives considered

- **Names from the aquarium name.** Forbidden by #38; needs escaping and breaks on a rename.
- **A dirty flag set by commands.** Change then Undo would stay unsaved.
- **A revision counter in `CommandHistory`.** Works for undo, but not for a change that restores the
  same content, and it ties saving to the history.
- **An index file.** Faster lists, but a second truth that can be stale or damaged.

## Consequences

- Asking "is it unsaved" costs one encode, so it is asked at a decision (load, leave, autosave
  tick) and never per frame.
- The first list of a session costs about 30 ms for each full tank. If that is felt, reading moves
  to a worker thread; the file rules stay.
- #227 adds its picture to "every file of the slot" (rule 3).

## Amendment 1 (#215, autosave)

- Status: Accepted (pull request for #215; gated by `needs:owner`). Rules 1 to 5, 7 and 8 stay in
  force; rule 6 is replaced by rule 9.
- Date: 2026-12-25

### Decision

9. **Unsaved is judged by content and by the own slot file.** The aquarium is unsaved when any of
   these holds:
   - there is no baseline: the own slot was deleted, or the aquarium was opened from the autosave
     (#215 B14), until the next successful save;
   - it has an own slot whose file is gone or no longer loads (#215 B16);
   - the hash of its save text, encoded with a fixed `modified` stamp, differs from the baseline
     taken at the last start, save or load. Fish positions (#229) stay out of this text.

   The file is checked cheaply first: the session remembers the SHA-256 of the own file's bytes
   from the last save or load. Equal bytes still load, so nothing is decoded. Only other bytes are
   decoded in full; when they load, the aquarium keeps its state (a file replaced from outside by
   another one that loads is not detected).
10. **The session is the only door to the save folder.** The menu lists slots through
    `AquariumSession.list_slots()`, not through `SaveSlots`, because the session must first end a
    running autosave (ADR 0019 rule 5).

### Consequences

- The question costs one encode and one file hash, about 20 ms for a full tank, and about 20 to
  30 ms more when the own file was changed from outside. It is still asked only at a decision; the
  autosave tick asks it on the worker thread.
- Size and modified time alone were rejected as the cheap check: a damaged file can keep both
  (whole-second times), and the hash costs only about 0.5 ms.

## Amendment 2 (#241, choosing the slot)

- Status: Accepted (pull request for #241; gated by `needs:owner`). Rules 1 to 5 and 7 to 10 stay
  in force.
- Date: 2026-12-30

### Context

Until #241 a save wrote only the own slot or a new one. The slot picker lets the player save over
any manual slot. Between showing the list and the answer to the replace question, the chosen file
can change.

### Decision

11. **Another slot is replaced only by `AquariumSession.save_to()`.** The menu calls it for the
    current save, or after the player confirmed the replace question. It reads the file again just
    before writing:

    | The file now | The own slot | Another slot |
    | --- | --- | --- |
    | Loads | Written | Written, but refused when the question said it is damaged |
    | Damaged | Written | Written |
    | Newer game version | Refused | Refused |
    | There, but cannot be read | Refused | Refused |
    | Gone | Written again in place | Refused |

    A refusal changes nothing: no file, own slot or unsaved state. It also drops what rule 4 keeps
    in memory about the file, so the next list reads it again. The autosave is never a target.
    Links are handled just before the write (ADR 0019 rule 8).

    A player who agreed to replace a damaged save was not asked about the aquarium that loads
    there again. That refusal has its own result kind, `SaveResult.Kind.LOADS_AGAIN`, and is no
    error: the menu rebuilds the list, and choosing the slot again asks by name and date. The other
    way round, a save that became damaged is written, because nothing more is lost than agreed.
12. **Without an own slot the menu asks where to save.** The menu opens the picker instead of
    calling `save()`. Rule 7 stays: when the own slot holds a newer file, Save makes a new slot
    without the picker.

### Consequences

- A replace costs one decode more than Save, about 20 to 30 ms for a full tank, once per press.
- #227 and #242 replace or remove their sidecar files in the same place.
