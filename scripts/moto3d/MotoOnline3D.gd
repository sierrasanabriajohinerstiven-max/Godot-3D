class_name MotoOnline3D
extends Control
## En línea: conectar con el servidor, crear una sala o entrar con un código, y la sala de espera
## (jugadores, listos y salida) con la misma interfaz del menú.

signal closed

const CONNECT_TIMEOUT_S := 8.0
const WIDTH := 460.0
const ERRORS := {
	"version": "Tu versión no coincide con la del servidor", "room_not_found": "No hay ninguna sala con ese código",
	"room_full": "La sala está llena", "room_busy": "La sala ya está corriendo", "not_host": "Solo el anfitrión puede hacer eso",
	"not_all_ready": "Faltan jugadores por estar listos", "not_enough_players": "Hacen falta más jugadores",
	"already_in_room": "Ya estás en una sala", "rate_limit": "Demasiados intentos, espera un momento", "server_full": "El servidor está lleno",
}

var _box: VBoxContainer
var _status: Label
var _address: LineEdit
var _code: LineEdit
var _busy := false
var _attempt := 0
var _pending := Callable()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = VBoxContainer.new()
	_box.position = Vector2(72, 64)
	_box.custom_minimum_size = Vector2(WIDTH, 0)
	_box.add_theme_constant_override("separation", 0)
	add_child(_box)
	var net := NetworkManager
	net.welcomed.connect(_on_welcomed)
	net.connection_failed.connect(_on_failed)
	net.disconnected.connect(_on_disconnected)
	net.error_received.connect(_on_error)
	net.lobby.room_changed.connect(_on_room)
	net.lobby.left.connect(_on_left)
	if net.lobby.in_room:
		_show_room()
	else:
		_show_connect()


## Vuelve atrás: de la sala a la conexión, y de la conexión al menú.
func back() -> void:
	if NetworkManager.lobby.in_room:
		NetworkManager.lobby.leave()
		return
	_attempt += 1
	NetworkManager.stop()
	closed.emit()


func _clear(title: String) -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_box.add_child(MotoUI.label(title, 44, Color.WHITE, 2))
	_status = MotoUI.label("", 17, MotoUI.SOFT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(WIDTH, 0)


## La sala puede haberse redibujado antes de que llegue el foco.
func _focus(b: Control) -> void:
	if b.is_inside_tree():
		b.grab_focus()


func _say(text: String, color: Color = MotoUI.SOFT) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)


func _caption(text: String) -> void:
	_box.add_child(MotoUI.label(text, 14, MotoUI.SOFT, 2))


# --- Conexión -------------------------------------------------------------------

func _show_connect() -> void:
	_busy = false
	_clear("En línea")
	_box.add_child(UITheme.spacer(22))
	var create := MotoUI.item("Crear sala", func() -> void: _connect_then(_create))
	_box.add_child(create)
	_box.add_child(UITheme.spacer(14))
	_caption("O ENTRA CON UN CÓDIGO")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	_code = MotoUI.field("MX-00000", 26)
	_code.custom_minimum_size.x = 280
	_code.max_length = 8
	_code.text_submitted.connect(func(_t: String) -> void: _connect_then(_join))
	row.add_child(_code)
	var enter := MotoUI.text_button("Entrar", 26, MotoUI.SOFT)
	enter.pressed.connect(func() -> void: _connect_then(_join))
	row.add_child(enter)
	_box.add_child(row)
	_box.add_child(UITheme.spacer(26))
	_caption("SERVIDOR")
	_address = MotoUI.field("dirección:puerto", 18)
	_address.text = _saved_address()
	_address.focus_exited.connect(_save_address)
	_box.add_child(_address)
	_box.add_child(UITheme.spacer(20))
	_box.add_child(_status)
	_box.add_child(UITheme.spacer(14))
	_box.add_child(MotoUI.item("Volver", back))
	_say("Juegas como %s. Comparte el código de la sala con tus amigos." % SaveManager.data.player_name)
	_focus.call_deferred(create)


## Los perfiles antiguos guardaron localhost: en la versión publicada pasan al servidor real.
func _saved_address() -> String:
	var a := str(SaveManager.data.settings.get("server_address", ""))
	if a == "" or (not OS.is_debug_build() and a.begins_with("127.0.0.1")):
		return NetProtocol.default_server_address()
	return a


func _save_address() -> void:
	var a := _address.text.strip_edges()
	if a != "" and a != str(SaveManager.data.settings.get("server_address", "")):
		SaveManager.data.settings["server_address"] = a
		SaveManager.commit()


func _connect_then(action: Callable) -> void:
	if _busy:
		return
	_save_address()
	if NetworkManager.is_client_connected() and NetworkManager.is_welcomed:
		action.call()
		return
	var host := _address.text.strip_edges()
	var port := NetProtocol.DEFAULT_PORT
	var idx := host.rfind(":")
	if idx > 0 and host.substr(idx + 1).is_valid_int():
		port = clampi(int(host.substr(idx + 1)), 1, 65535)
		host = host.substr(0, idx)
	if host == "":
		_say("Escribe la dirección del servidor.", MotoUI.BAD)
		return
	_pending = action
	_busy = true
	_attempt += 1
	var mine := _attempt
	_say("Conectando con el servidor…", Color.WHITE)
	if NetworkManager.connect_to_server(host, port, SaveManager.data.player_name, SaveManager.data.player_id) != OK:
		_fail("No se pudo iniciar la conexión.")
		return
	await get_tree().create_timer(CONNECT_TIMEOUT_S, true, false, true).timeout
	if _busy and mine == _attempt:
		_fail("El servidor no responde. Revisa la dirección y que esté encendido.")


func _fail(text: String) -> void:
	_busy = false
	_pending = Callable()
	NetworkManager.stop()
	_say(text, MotoUI.BAD)


func _create() -> void:
	NetworkManager.lobby.create_room(SaveManager.data.selected_vehicle, NetProtocol.TRACK_3D)


func _join() -> void:
	var code := NetProtocol.normalize_code(_code.text)
	if not NetProtocol.is_valid_room_code(code):
		_say("El código es como MX-48291.", MotoUI.BAD)
		return
	NetworkManager.lobby.join_room(code, SaveManager.data.selected_vehicle)


func _on_welcomed(_info: Dictionary) -> void:
	if not _busy:
		return
	_busy = false
	_say("Conectado.")
	var action := _pending
	_pending = Callable()
	if action.is_valid():
		action.call()


func _on_failed() -> void:
	if _busy:
		_fail("No se pudo conectar con el servidor.")


func _on_disconnected() -> void:
	_show_connect()
	_say("Se perdió la conexión con el servidor.", MotoUI.BAD)


func _on_error(code: String, message: String) -> void:
	_busy = false
	_say(str(ERRORS.get(code, message)), MotoUI.BAD)


func _on_room(_room: Dictionary) -> void:
	_show_room()


func _on_left(_reason: String) -> void:
	_show_connect()


# --- Sala -----------------------------------------------------------------------

func _show_room() -> void:
	_busy = false
	var lobby := NetworkManager.lobby
	var me := lobby.my_entry()
	_clear(lobby.code())
	_caption("CÓDIGO DE LA SALA")
	_box.add_child(UITheme.spacer(22))
	var players := lobby.players()
	for i in NetProtocol.MAX_PLAYERS_3D:
		_box.add_child(_player_row(players[i] if i < players.size() else {}))
		_box.add_child(MotoUI.rule())
	_box.add_child(UITheme.spacer(16))
	var main: Button
	if lobby.is_host():
		main = MotoUI.item("Empezar carrera", lobby.start_race)
		main.disabled = not lobby.can_start()
		if players.size() < NetProtocol.MIN_PLAYERS_TO_START:
			_say("Esperando jugadores. Comparte el código.")
		elif main.disabled:
			_say("Esperando a que todos estén listos.")
		else:
			_say("Todos listos.")
	else:
		var ready_now := bool(me.get("ready", false))
		main = MotoUI.item("No estoy listo" if ready_now else "Estoy listo", func() -> void: lobby.set_ready(not ready_now))
		_say("El anfitrión empieza la carrera.")
	_box.add_child(main)
	var copy := MotoUI.item("Copiar código", _copy_code)
	_box.add_child(copy)
	_box.add_child(MotoUI.item("Salir de la sala", back))
	_box.add_child(UITheme.spacer(10))
	_box.add_child(_status)
	_focus.call_deferred(copy if main.disabled else main)


func _player_row(p: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(WIDTH, 46)
	var empty := p.is_empty()
	var text := "Libre" if empty else str(p.name) + ("  ·  anfitrión" if p.host else "")
	var mine := not empty and int(p.id) == NetworkManager.my_peer_id
	var name_l := MotoUI.label(text, 22, Color(1, 1, 1, 0.25) if empty else (Color.WHITE if mine else Color(1, 1, 1, 0.8)))
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_l)
	if not empty:
		var ok := bool(p.connected) and (bool(p.ready) or bool(p.host))
		var st := MotoUI.label("Desconectado" if not p.connected else ("Listo" if ok else "Esperando"), 18, MotoUI.accent() if ok else Color(1, 1, 1, 0.4))
		st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(st)
	return row


func _copy_code() -> void:
	DisplayServer.clipboard_set(NetworkManager.lobby.code())
	_say("Código copiado.", Color.WHITE)
