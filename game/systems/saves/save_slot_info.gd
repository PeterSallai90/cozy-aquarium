class_name SaveSlotInfo
extends RefCounted
## One entry of the save list (#214). Plain record, no Node.

## The name of the slot file. Internal: it is never shown to the player.
var file_name: String = ""
## The name stored in the file; empty for a file that cannot be read.
var aquarium_name: String = ""
## The stored label of the save (#242), uncleaned; empty without one, for the autosave and for
## every kind other than OK.
var label: String = ""
## The save stamp in UTC (YYYY-MM-DDTHH:MM:SSZ); empty when the file has no readable one.
var modified: String = ""
var kind: SaveResult.Kind = SaveResult.Kind.OK
## The picture of the save (#227); null without one that belongs to it, and for every kind other
## than OK.
var picture: Image = null
## The one autosave slot (#215).
var is_autosave: bool = false
