class_name PictureTaker
extends Node
## Takes the picture of a save (ADR 0018 rule 20): the shared 3D world, drawn once off screen with a
## copy of the current camera. The UI is not in that viewport, and the editing aids are on a render
## layer the picture camera leaves out.
##
## take() draws at once and waits for the picture; it also works while the window is minimised. Call
## it from _process or an input handler, never from a draw callback. request() does not wait: the
## picture is drawn with the next normal frame and handed over some frames later (ADR 0019 rule 9).

## Twice the stored size, so that scaling down smooths the edges. The viewport has no MSAA: it would
## compile pipelines of its own, which stalled the first save for seconds.
const DRAW_SIZE: Vector2i = Vector2i(640, 360)

var _viewport: SubViewport = null
var _camera: Camera3D = null
## The number of the running request; the handlers of an older one do nothing.
var _request_number: int = 0
## The `done` of the running request; not valid without one.
var _done: Callable = Callable()
var _pending: bool = false
## What is connected to frame_post_draw for the running request.
var _on_frame: Callable = Callable()


## The view of the current camera as a 16:9 image; null headless or without a camera. A running
## request is dropped first: this draw would finish it.
func take() -> Image:
	_drop_request()
	if not _set_up():
		return null
	# Only the own viewport is drawn: the window's is paused for this one draw.
	var window_rid: RID = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_update_mode(window_rid, RenderingServer.VIEWPORT_UPDATE_DISABLED)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.force_draw(false)
	RenderingServer.viewport_set_update_mode(
		window_rid, RenderingServer.VIEWPORT_UPDATE_WHEN_VISIBLE
	)
	return _viewport.get_texture().get_image()


## Asks for the view of the current camera without waiting: true when `done` will be called with the
## image, or with null on an error. False, and `done` is never called, headless, without a camera,
## while the window cannot draw and while a request is running.
func request(done: Callable) -> bool:
	if _pending or RenderingServer.get_rendering_device() == null or not _set_up():
		return false
	if not DisplayServer.window_can_draw(get_window().get_window_id()):
		return false
	_request_number += 1
	_done = done
	_pending = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_on_frame = _read_back.bind(_request_number)
	RenderingServer.frame_post_draw.connect(_on_frame, CONNECT_ONE_SHOT)
	return true


func _exit_tree() -> void:
	_drop_request()


## Readies the picture camera; false when there is nothing to draw with.
func _set_up() -> bool:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return false
	var source: Camera3D = get_viewport().get_camera_3d()
	if source == null:
		return false
	if _viewport == null:
		_build()
	_copy(source)
	return true


## The frame with the picture has been drawn.
func _read_back(number: int) -> void:
	if number != _request_number:
		return
	var texture: RID = RenderingServer.texture_get_rd_texture(_viewport.get_texture().get_rid())
	var error: Error = RenderingServer.get_rendering_device().texture_get_data_async(
		texture, 0, _deliver.bind(number)
	)
	if error != OK:
		_answer(null)


## The data of the draw texture, RGBA8.
func _deliver(data: PackedByteArray, number: int) -> void:
	if number != _request_number:
		return
	var image: Image = null
	if data.size() == DRAW_SIZE.x * DRAW_SIZE.y * 4:
		image = Image.create_from_data(DRAW_SIZE.x, DRAW_SIZE.y, false, Image.FORMAT_RGBA8, data)
	_answer(image)


func _answer(image: Image) -> void:
	var done: Callable = _done
	_drop_request()
	if done.is_valid():
		done.call(image)


func _drop_request() -> void:
	_request_number += 1
	_done = Callable()
	_pending = false
	if _on_frame.is_valid() and RenderingServer.frame_post_draw.is_connected(_on_frame):
		RenderingServer.frame_post_draw.disconnect(_on_frame)
	_on_frame = Callable()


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
