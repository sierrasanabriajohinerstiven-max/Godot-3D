class_name MotoApp
extends RefCounted
## MotoStith 3D como juego aparte: el ejecutable propio lleva la etiqueta "moto3d" (o, en
## desarrollo, el argumento --moto3d) y arranca en su menú en vez del juego de inglés.

const MENU := "res://scenes/moto3d/MotoMenu3D.tscn"
const COLORS := [
	["MORADO", Color(0.56, 0.24, 1.0)], ["NARANJA", Color(1.0, 0.45, 0.08)], ["ROJO", Color(0.92, 0.12, 0.14)],
	["AZUL", Color(0.15, 0.45, 1.0)], ["VERDE", Color(0.2, 0.8, 0.3)], ["AMARILLO", Color(1.0, 0.82, 0.1)],
	["BLANCO", Color(0.92, 0.92, 0.95)], ["NEGRO", Color(0.12, 0.12, 0.14)],
]


static func standalone() -> bool:
	return OS.has_feature("moto3d") or OS.get_cmdline_user_args().has("--moto3d")


## Menú al que vuelven las carreras 3D.
static func menu_scene() -> String:
	return MENU if standalone() else RaceScene.MAIN_MENU


static func color_index() -> int:
	if SaveManager.data == null:
		return 0
	return clampi(int(SaveManager.data.settings.get("moto3d_color", 0)), 0, COLORS.size() - 1)


static func set_color_index(i: int) -> void:
	SaveManager.data.settings["moto3d_color"] = posmod(i, COLORS.size())
	SaveManager.commit()


static func player_color() -> Color:
	return COLORS[color_index()][1]
