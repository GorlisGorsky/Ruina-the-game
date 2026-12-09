extends Node
## «Відгук» інтерфейсу для всіх екранів одразу, без правок у кожному.
##
## • Кнопка при натисканні коротко «вдавлюється» й клацає (звук з мети «sfx»,
##   типово ui_tap; лист — seal_stamp тощо).
## • Недоступна кнопка на дотик глухо стукає й показує причину (її tooltip_text):
##   на телефоні звичайні спливні підказки не з'являються.
## • Перемикання вкладок шурхотить аркушем.

const HINT_SECONDS := 3.0

var _layer: CanvasLayer
var _hint: PanelContainer = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(n: Node) -> void:
	if n is BaseButton:
		var b := n as BaseButton
		b.pressed.connect(_on_pressed.bind(b))
		b.gui_input.connect(_on_button_input.bind(b))
	elif n is TabContainer:
		(n as TabContainer).tab_changed.connect(func(_i: int) -> void:
			_hide_hint()
			Audio.play_sfx("ui_tab"))


func _on_pressed(b: BaseButton) -> void:
	_hide_hint()
	if b.has_meta("sfx"):
		var id := str(b.get_meta("sfx"))
		if id != "":
			Audio.play_sfx(id)
	else:
		Audio.play_sfx("ui_tap")
	bump(b)


## Коротке «вдавлення»: масштаб 0,95 → 1 з пружним відскоком.
func bump(c: Control, amount: float = 0.95) -> void:
	if not is_instance_valid(c) or not c.is_inside_tree():
		return
	c.pivot_offset = c.size / 2.0
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2(amount, amount), 0.05)
	tw.tween_property(c, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_button_input(ev: InputEvent, b: BaseButton) -> void:
	if not b.disabled:
		return
	if not (ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT):
		return
	var pos: Vector2 = (ev as InputEventMouseButton).global_position
	if ev.pressed:
		b.set_meta("_tap_from", pos)
		return
	# Палець гортав список, а не торкався кнопки — мовчимо.
	if not b.has_meta("_tap_from") or (b.get_meta("_tap_from") as Vector2).distance_to(pos) > 14.0:
		return
	b.remove_meta("_tap_from")
	Audio.play_sfx("ui_error")
	var why := b.tooltip_text.strip_edges()
	if why != "":
		show_hint(b, why)


## Підказка-картуш біля елемента; зникає сама або від наступного натискання.
func show_hint(anchor: Control, text: String) -> void:
	_hide_hint()
	var panel := PanelContainer.new()
	panel.theme = load("res://ui/theme.tres")
	panel.theme_type_variation = &"TooltipPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.theme_type_variation = &"TooltipLabel"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(minf(560.0, maxf(260.0, text.length() * 9.0)), 0)
	label.text = text
	panel.add_child(label)
	_layer.add_child(panel)
	_hint = panel
	if not anchor.tree_exiting.is_connected(_hide_hint):
		anchor.tree_exiting.connect(_hide_hint, CONNECT_ONE_SHOT)
	await get_tree().process_frame
	if not is_instance_valid(panel):
		return
	var vp := anchor.get_viewport_rect().size
	var r := anchor.get_global_rect()
	var sz := panel.get_combined_minimum_size()
	var pos := Vector2(r.position.x + (r.size.x - sz.x) / 2.0, r.position.y - sz.y - 8.0)
	if pos.y < 8.0:
		pos.y = r.end.y + 8.0
	pos.x = clampf(pos.x, 8.0, vp.x - sz.x - 8.0)
	pos.y = clampf(pos.y, 8.0, vp.y - sz.y - 8.0)
	panel.position = pos
	panel.modulate.a = 0.0
	var tw := panel.create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.12)
	tw.tween_interval(HINT_SECONDS)
	tw.tween_property(panel, "modulate:a", 0.0, 0.3)
	tw.tween_callback(panel.queue_free)


func _hide_hint() -> void:
	if is_instance_valid(_hint):
		_hint.queue_free()
	_hint = null


func _input(event: InputEvent) -> void:
	# Будь-яке нове натискання ховає підказку (крім того, що її щойно викликало).
	if _hint != null and ((event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed)):
		_hide_hint()
