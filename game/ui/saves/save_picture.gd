class_name SavePicture
extends PanelContainer
## The picture of a save in a row (#227). Without one the panel itself is the placeholder, drawn by
## the theme.

@onready var _picture: TextureRect = $Picture


## Null shows the placeholder.
func show_picture(image: Image) -> void:
	_picture.texture = null if image == null else ImageTexture.create_from_image(image)
