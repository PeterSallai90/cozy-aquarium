class_name PictureTaker
extends Node
## Takes the picture of a save (ADR 0018 rule 20): the shared 3D world, drawn once off screen with a
## copy of the current camera. The UI is not in that viewport, and the editing aids are on a render
## layer the picture camera leaves out. It also works while the window is minimised.
##
## take() draws at once: call it from _process or an input handler, never from a draw callback.

## Twice the stored size, so that scaling down smooths the edges. The viewport has no MSAA: it would
## compile pipelines of its own, which stalled the first save for seconds.
const DRAW_SIZE: Vector2i = Vector2i(640, 360)

var _viewport: SubViewport = null
var _camera: Camera3D = null


## The view of the current camera as a 16:9 image; null headless or without a camera.
func take() -> Image:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return null
	var window: Viewport = get_viewport()
	var source: Camera3D = window.get_camera_3d()
	if source == null:
		return null
	if _viewport == null:
		_build()
	_copy(source)
	# Only the own viewport is drawn: the window's is paused for this one draw.
	var window_rid: RID = window.get_viewport_rid()
	RenderingServer.viewport_set_update_mode(window_rid, RenderingServer.VIEWPORT_UPDATE_DISABLED)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.force_draw(false)
	RenderingServer.viewport_set_update_mode(
		window_rid, RenderingServer.VIEWPORT_UPDATE_WHEN_VISIBLE
	)
	return _viewport.get_texture().get_image()


## Made on the first picture and kept, with updates disabled between pictures.
func _build() -> void:
	_viewport = SubViewport.new()
	_viewport.size = DRAW_SIZE
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera = Camera3D.new()
	_viewport.add_child(_camera)
	add_child(_viewport)
	_camera.current = true


## In a window of another shape the projection of the source (ADR 0005) makes the 16:9 picture the
## centre part of the view.
func _copy(source: Camera3D) -> void:
	_camera.global_transform = source.global_transform
	_camera.fov = source.fov
	_camera.keep_aspect = source.keep_aspect
	_camera.near = source.near
	_camera.far = source.far
	_camera.cull_mask = source.cull_mask & ~RenderLayers.EDITING_AIDS
	# Without this the first picture is taken from the world origin.
	_camera.force_update_transform()
