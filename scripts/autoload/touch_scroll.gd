extends Node
## Прокрутка списків пальцем, навіть коли палець ліг на кнопку.
##
## Godot віддає дотик кнопці, і ScrollContainer його не бачить: гортати можна було
## лише з «сірої зони». Тут ми самі стежимо за натисканням: якщо палець зрушив
## далі за поріг, гортаємо найближчий ScrollContainer (або RichTextLabel з
## прокруткою) і скасовуємо натискання кнопки, щоб вона не спрацювала при відпусканні.
## Працює з мишею теж (на Android дотик приходить як емульована миша).

const DRAG_THRESHOLD := 14.0  # пікселі базової роздільності 1280x720
const FLING_DECAY := 6.0  # як швидко гасне інерція після відпускання

var _target: Control = null  # що гортаємо
var _pressed_control: Control = null
var _start_pos := Vector2.ZERO
var _start_scroll := Vector2.ZERO
var _last_pos := Vector2.ZERO
var _last_time := 0.0
var _velocity := Vector2.ZERO
var _dragging := false
var _tracking := false
var _fling_target: Control = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_begin(mb.position)
		else:
			_end()
	elif event is InputEventMouseMotion and _tracking:
		var mm := event as InputEventMouseMotion
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			_end()
			return
		_move(mm.position)
		if _dragging:
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _fling_target == null or not is_instance_valid(_fling_target) or not _fling_target.is_visible_in_tree():
		_fling_target = null
		return
	if _velocity.length() < 20.0:
		_fling_target = null
		return
	var before := _get_scroll(_fling_target)
	_set_scroll(_fling_target, before - _velocity * delta)
	if _get_scroll(_fling_target) == before:
		_fling_target = null  # уперлися в край
		return
	_velocity *= maxf(0.0, 1.0 - FLING_DECAY * delta)


func _begin(pos: Vector2) -> void:
	_fling_target = null
	_tracking = false
	_dragging = false
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered == null or hovered is ScrollBar:
		return
	var target := _scrollable_ancestor(hovered)
	if target == null:
		return
	if target == hovered and target is ScrollContainer:
		return  # «сіра зона»: тут ScrollContainer гортає сам
	_target = target
	_pressed_control = hovered
	_start_pos = pos
	_last_pos = pos
	_last_time = Time.get_ticks_msec() / 1000.0
	_start_scroll = _get_scroll(target)
	_velocity = Vector2.ZERO
	_tracking = true


func _move(pos: Vector2) -> void:
	if _target == null or not is_instance_valid(_target):
		_tracking = false
		return
	var local_delta := _to_local_delta(_target, pos - _start_pos)
	if not _dragging:
		if local_delta.length() < DRAG_THRESHOLD:
			return
		_dragging = true
		_cancel_press(_pressed_control)
	_set_scroll(_target, _start_scroll - local_delta)
	var now := Time.get_ticks_msec() / 1000.0
	var dt := maxf(now - _last_time, 0.001)
	var step := _to_local_delta(_target, pos - _last_pos) / dt
	_velocity = _velocity.lerp(step, 0.5)
	_last_pos = pos
	_last_time = now


func _end() -> void:
	if _dragging and _target != null and is_instance_valid(_target):
		_fling_target = _target
	_tracking = false
	_dragging = false
	_target = null
	_pressed_control = null


## Найближчий предок (або сам вузол), який уміє гортатися в потрібний бік.
func _scrollable_ancestor(c: Node) -> Control:
	var node := c
	while node != null:
		if node is ScrollContainer:
			var sc := node as ScrollContainer
			var bar := sc.get_v_scroll_bar()
			var hbar := sc.get_h_scroll_bar()
			if (bar != null and bar.max_value > bar.page + 0.5) or (hbar != null and hbar.max_value > hbar.page + 0.5):
				return sc
		elif node is RichTextLabel and (node as RichTextLabel).scroll_active:
			var vb := (node as RichTextLabel).get_v_scroll_bar()
			if vb != null and vb.max_value > vb.page + 0.5:
				return node as Control
		node = node.get_parent()
	return null


func _get_scroll(t: Control) -> Vector2:
	if t is ScrollContainer:
		var sc := t as ScrollContainer
		return Vector2(sc.scroll_horizontal, sc.scroll_vertical)
	if t is RichTextLabel:
		return Vector2(0, (t as RichTextLabel).get_v_scroll_bar().value)
	return Vector2.ZERO


func _set_scroll(t: Control, v: Vector2) -> void:
	if t is ScrollContainer:
		var sc := t as ScrollContainer
		if sc.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			sc.scroll_horizontal = roundi(v.x)
		if sc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			sc.scroll_vertical = roundi(v.y)
	elif t is RichTextLabel:
		(t as RichTextLabel).get_v_scroll_bar().value = v.y


## Зсув пальця у вікні → зсув у координатах контейнера (з урахуванням масштабу).
func _to_local_delta(t: Control, d: Vector2) -> Vector2:
	var xf := t.get_global_transform_with_canvas().affine_inverse()
	return xf.basis_xform(d)


## Кнопка не спрацює при відпусканні: вимкнення скидає її стан натискання.
func _cancel_press(c: Control) -> void:
	var node: Node = c
	while node != null and not (node is BaseButton):
		if node is ScrollContainer:
			return
		node = node.get_parent()
	if node is BaseButton:
		var b := node as BaseButton
		if not b.disabled:
			b.disabled = true
			b.disabled = false
