# ADR 0018: Save slot files, the own slot and the unsaved state

- Status: Accepted (pull request for #214; gated by `needs:owner`)
- Date: 2026-12-23; Amendment 1 (#215): 2026-12-25; Amendment 2 (#241): 2026-12-30;
  Amendment 3 (#242): 2026-12-30; Amendment 4 (#227): 2026-12-31
- Decision log reference: none (no row in the decisions table changes); implements the manual saves
  of D17
- Issue: #214 (save slots). Used by #215 (autosave), #223 (main menu), #227 (thumbnails), #229
  (fish positions) and #242 (save labels). Shared words and rules: #38.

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

## Amendment 3 (#242, save labels)

- Status: Accepted (pull request for #242; gated by `needs:owner`). Rules 1 to 5 and 7 to 12 stay
  in force; rules 3 and 11 also cover the label file.
- Date: 2026-12-30

### Context

A manual save can have a label, a name of its own apart from the aquarium name. Renaming a save must
not change its content, its `modified` stamp or whether the open aquarium counts as saved. A label
must never end up on other content, also when a replace fails or is interrupted.

### Decision

13. **The label is a sidecar file.** The label of `<name>.json` is in `<name>.label` in the same
    folder: UTF-8 JSON, written with `SaveStore.write_atomic`, for example
    `{"label": "Before the big rocks"}`. No file means no label. The save file, its keys and
    `format_version` do not change. Only `SaveLabels` (`game/systems/saves/`) reads and writes label files; it belongs to
    `SaveSlots`.
    - A label file that is missing, unreadable, larger than 64 KiB or not in this form counts as no
      label, and listing never changes it. A readable label is kept as it is stored, also when it
      breaks the name rules.
    - The label is read at every listing and is not part of what rule 4 keeps in memory.
    - The autosave never has a label. Only a manual slot that loads shows one.
14. **A label belongs to the file name, and during a replace to the old bytes.** Saving to the own
    slot leaves the label file alone, so the label stays. Before another slot is replaced, its label
    file gets a second key, `only_for`, with the SHA-256 of the save file as it is then. A label with
    `only_for` counts only while the save file has that hash.
    - The write succeeds: the label no longer counts, and its file is removed. If that fails, the
      file has no effect.
    - The write fails: the old bytes are still there, the label counts, and `only_for` is taken out
      again.
    - The game stops in between: the hash decides, whichever bytes are there.
    - The label file cannot be read or marked: the slot is not written (`WRITE_FAILED`).
    - Before the own slot is written, a leftover `only_for` is resolved: taken out when the hash
      fits, else the label file is removed.
15. **A new save writes its label first.** If the label cannot be written, no save is made. If the
    save then fails, the label file is removed. One that is left over does no harm: rule 1 never
    gives its id to another slot.
16. **A rename writes only the label file.** `AquariumSession.rename_slot()` first ends a running
    autosave (rule 10), then reads the save again and refuses one that does not load. An empty label
    removes the file. It is no Command and touches no model, history, own slot, baseline or autosave.

    Delete removes the label file before the `.json` (rule 3).

### Alternatives considered

- **An optional key in the save file.** One file, and label and content always change together. But
  every rename would write the whole aquarium again, the hash of the own file and the content hash
  would need exceptions so that a rename leaves the aquarium saved, and the format would need a new
  version that older builds refuse, for a text that is no part of the aquarium.
- **Always tie the label to the hash of the save file**, as `autosave.link` does. Every Save would
  then have to write the label again, and a stop between the two writes would lose it.
- **Remove the label before a replace.** A failed write would leave the old content without its
  label.
- **One file with all labels.** A second truth about the folder, as the index file above, and one
  damaged file would lose every label.
- **`ConfigFile`, as for `autosave.link`.** A file that does not parse raises engine errors. The
  strict reader `SaveJson` does not.

### Consequences

- A save copied by hand to another PC keeps its label only when both files are copied.
- A save file replaced outside the game keeps the label of its name.
- If `only_for` cannot be taken out before the own slot is written, the save goes on and the label
  is lost. This needs an earlier failed or interrupted replace and a second failed write.
- Listing reads one small file more for each slot that has a label.

## Amendment 4 (#227, save pictures)

- Status: Accepted (pull request for #227; gated by `needs:owner`). Rules 1 to 5 and 7 to 16 stay
  in force; rule 3 also covers the picture file.
- Date: 2026-12-31

### Context

Each save shows a picture of the aquarium from the current camera angle, without menus, buttons and
editing aids. A save must succeed without its picture, and an old picture must never be shown for a
new save. That can happen in three ways: the game stops between the two writes, a save comes back
from its `.tmp` file (rule 2), or another program holds the old picture, so that it can be neither
replaced nor removed. Removing the old picture before the save is written closes only the first two,
and costs a good save its picture when the write then fails.

Measured in Godot 4.7.2 (Ryzen 7 5700X, RX 6800 XT, main scene at 1920x1080):

| Step | Time |
| --- | --- |
| Draw 640x360 off screen and read it back at once | 2 to 49 ms, median 3 to 19 ms by setting |
| The same without waiting for the result | 0.1 ms, the picture comes 2 frames later |
| Encode 320x180 as PNG (59 to 86 KB) | 8 to 12 ms |
| Decode that PNG | 0.6 to 1.1 ms |
| Manual save, without and with a picture (9 items, 12 fish) | 28 to 57 ms, 52 to 98 ms |

Reading back at once waits until the graphics card has finished the frames before it, so its time
depends on what is still being drawn and on the display, more than on the picture.

### Decision

17. **The picture is a sidecar file.** The picture of `<name>.json` is `<name>.png` in the same
    folder, for the autosave `autosave.png`: 320x180 pixels, written with `SaveStore.write_atomic`
    after the save file was written. The save file does not change. Only `SavePictures`
    (`game/systems/saves/`) reads and writes picture files; it belongs to `SaveSlots`.
18. **A picture belongs to the bytes of its save.** After the PNG data the file has 64 more bytes:
    the SHA-256, as lowercase hex text, of the PNG data followed by the SHA-256 text of the save
    file. PNG readers ignore them. A picture counts only when this value fits both. A picture of
    other content, a damaged one and a foreign one are therefore never shown, and never reach the
    PNG decoder, which would print engine errors.
    - The save is not written: the old picture still fits and stays.
    - The save is written but the picture is not: the old picture is removed. If that fails too, it
      no longer fits.
    - Neither case is reported to the player: the save itself is good.
19. **Delete order.** The `.tmp` of the save, the picture and its `.tmp`, then the label or link
    files, the `.json` last. The picture goes first because it is the smallest loss when the delete
    stops halfway.
20. **A manual save takes its picture at once, by a function handed to the session.** `AquariumSession` gets a
    `func() -> Image`; without one, or when it returns null, a save has no picture. In the game it is
    `PictureTaker.take()` (`game/systems/camera/`). It draws the shared 3D world once into a
    `SubViewport` of its own, with a copy of the current camera, using `RenderingServer.force_draw`
    while the window's own viewport is paused, and reads the result back. The UI is not in that
    viewport. This also works while the window is minimised, when the game draws no frames. Headless
    it returns null. The autosave does not wait for its picture (ADR 0019 rule 9).
    - The `SubViewport` has no anti-aliasing. It is drawn at twice the stored size, and scaling
      down smooths the edges. MSAA needs render pipelines that nothing else in the game uses:
      compiling them stalled the first picture for 6.9 s with 4x and 10 s with 2x. Without it the
      first picture took about 20 ms.
21. **Editing aids are on render layer 20.** The placement ghost and the fish name labels are drawn
    only on that layer (`RenderLayers.EDITING_AIDS`), and the picture camera leaves it out. The
    selection glow is an overlay on the item itself, so its shader draws nothing for a camera without
    that layer (`CAMERA_VISIBLE_LAYERS`). Photo mode (#44) can use the same layer.

### Alternatives considered

- **Take the window's picture.** The UI is in it. Hiding the UI for a frame would flicker, and a
  minimised window draws nothing.
- **Draw the picture of a manual save with the next normal frame.** Every load, list and delete
  would have to wait for a picture still to come, and none comes while the window is minimised. The
  autosave already has a running state that those calls end first, so there it fits.
- **Keep a copy of the last drawn view.** Costs time all the while for a picture that is needed
  every few minutes.
- **The hash in the file name or in a third file.** More files to find, replace and remove.

### Consequences

- A save copied by hand to another PC keeps its picture only when both files are copied. A save file
  replaced outside the game shows the placeholder until it is saved again.
- Saves made before #227 show the placeholder until they are saved again.
- Listing costs about 1 to 2 ms more for each slot.
- A manual save takes about 40 ms longer, once per press, with the menu open. The 33 ms limit is
  for the autosave (#215 B8).
