class_name World3DView
extends Node3D
## Vista 3D de la carrera. Las físicas de salto/pendiente no cambian: la moto sigue
## simulándose en el plano 2D (x, y) con VehiclePhysics y VerletRig. Este nodo LEE
## la simulación y la dibuja en un mundo 3D, y añade un eje propio: el CARRIL (z),
## para moverse a lo ancho de la pista (A / D, stick derecho o LB / RB).
## Monedas y nitros se reparten a lo ancho: solo se recogen pasando por su carril.
##
## Aspecto: terreno con sombreado suave (sin facetas), colinas con ruido natural, árboles de
## copa irregular, pasto denso que se mece con el viento, moto y piloto modelados con volumen.
##
## Conversión: 100 px del juego = 1 m.  (x, y)₂D → (x·S, −y·S, carril)₃D.
## La pista corre a lo largo de +X; el eje Z es la profundidad (ancho de la pista, +Z = derecha).
##
## Teclas: V = cambiar entre 2D y 3D · C = cambiar cámara (detrás / lateral / cine) · A / D = carril.

const S := 0.01                ## m por px.
const ROAD_HALF := 6.0         ## m: medio ancho de la pista (12 m en total).
const LANE_LIMIT := ROAD_HALF - 0.75   ## m: hasta dónde llega la moto (antes de las pacas).
const VALLEY_HALF := 95.0      ## m: hasta dónde llega el suelo a cada lado.
const SKIRT := 3.0             ## m: alto del talud bajo el borde de la pista.
const PICKUP_LANE_TOL := 1.1   ## m: distancia lateral máxima para recoger una moneda o un nitro.
const LETTER_LANE_TOL := 2.4   ## m: las letras (inglés) son más fáciles de coger.
const STEER_MAX := 9.0         ## m/s: velocidad lateral máxima.
const GRASS_CHUNK := 50.0      ## m: el pasto se agrupa en tramos que se ocultan lejos de la cámara.

enum CamMode { CHASE, SIDE, CINEMA }

var scene: RaceScene
var moto: Motorcycle
var track: TrackManager
var track_data: TrackData
var vehicle: VehicleData

var enabled_3d: bool = true
var cam_mode: CamMode = CamMode.CHASE

## Carril actual de la moto local (m, 0 = centro) y su velocidad lateral.
var lane: float = 0.0
var lane_vel: float = 0.0
var steer_enabled: bool = true   ## Si es false, los objetos van al centro y no hay carriles.
var _mobile: bool = false        ## Controles táctiles: botones de carril en pantalla en vez de A / D.

var camera: Camera3D
var _me: Dictionary = {}              ## Modelo 3D de la moto local.
var _bike: Node3D
var _rear3d: Node3D
var _remotes3d: Dictionary = {}       ## RemoteBike → modelo 3D del rival.
var _ragdoll_root: Node3D
var _ragdoll_parts: Dictionary = {}   ## RigidBody2D → MeshInstance3D
var _pickups: Dictionary = {}         ## Node2D (moneda, nitro, letra) → Node3D
var _pickup_lane: Dictionary = {}     ## Node2D → carril (m)
var _cam_pos: Vector3 = Vector3.ZERO
var _cam_look: Vector3 = Vector3.ZERO
var _cam_ready: bool = false
var _time: float = 0.0
var _yaw: float = 0.0
var _roll: float = 0.0
var _was_crashed: bool = false
var _hidden_2d: Array[CanvasItem] = []
var _hidden_layers: Array[CanvasLayer] = []
var _dust: GPUParticles3D
var _mud_fx: GPUParticles3D
var _rng := RandomNumberGenerator.new()
var _lane_seed: float = 0.0
var _smooth_x0: float = 0.0
var _smooth_cache: PackedFloat32Array = PackedFloat32Array()
var _tnoise := FastNoiseLite.new()    ## Relieve suave del campo (colinas y ondulaciones).
var _cnoise := FastNoiseLite.new()    ## Manchas de color del pasto (zonas secas, más verdes...).

# Paleta tomada de los mismos colores del 2D, llevada a tonos más naturales.
var _ground_col: Color
var _dry_col: Color
var _road_col: Color
var _mount_col: Color
var _mesa_col: Color
var _forest_col: Color
var _night: bool = false


func setup(p_scene: RaceScene) -> void:
	scene = p_scene
	moto = scene.moto
	track = scene.track
	track_data = scene.track_data
	vehicle = scene.vehicle_data
	_rng.seed = hash(String(track_data.biome)) + track.points.size()
	_lane_seed = _rng.randf() * TAU
	_mobile = GameManager.show_touch_controls or OS.get_cmdline_user_args().has("--touch")
	_tnoise.seed = _rng.randi()
	_tnoise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_tnoise.fractal_octaves = 4
	_tnoise.frequency = 0.018
	_cnoise.seed = _rng.randi()
	_cnoise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_cnoise.fractal_octaves = 3
	_cnoise.frequency = 0.04
	_build_smooth_cache()
	_palette()
	_build_environment()
	_build_ground()
	_build_extra_bodies()
	_build_water()
	_build_mountains()
	_build_clouds()
	_build_trees()
	_build_grass()
	_build_rocks_and_bushes()
	_build_barriers()
	_build_gates()
	_build_props()
	_me =_make_bike(vehicle, 7, "")
	_bike = _me.bike
	_rear3d = _me.rear
	_build_dust()
	camera = Camera3D.new()
	camera.fov = 65.0
	camera.near = 0.05
	camera.far = 900.0
	add_child(camera)
	# Las pruebas automáticas (sin pantalla) no usan carriles: recogen como en 2D.
	if steer_enabled and DisplayServer.get_name() != "headless":
		CoinPickup.lane_gate = _lane_ok
		NitroPickup.lane_gate = _lane_ok
		LetterPickup.lane_gate = _lane_ok
		if scene.race != null:
			scene.race.race_started.connect(_show_steer_hint)
	set_3d(bool(SaveManager.data.settings.get("view_3d", true)))


func _exit_tree() -> void:
	CoinPickup.lane_gate = Callable()
	NitroPickup.lane_gate = Callable()
	LetterPickup.lane_gate = Callable()


func _show_steer_hint() -> void:
	await get_tree().create_timer(1.2, false).timeout
	if enabled_3d and is_instance_valid(scene) and scene.hud != null:
		scene.hud.show_banner("TAP LANE  TO MOVE SIDEWAYS" if _mobile else "A / D  TO CHANGE LANE", UITheme.GOLD, 2.6)


# --- Paleta -----------------------------------------------------------------

func _palette() -> void:
	var t := track_data
	_night = t.biome == &"noche" or t.biome == &"halloween" or t.biome == &"luna" or t.biome == &"ciudad" or t.biome == &"navidad"
	# Verdes de campo reales: menos saturados y más oscuros que el 2D.
	# Estilo arcade: verdes vivos y limpios (sin llegar a neón).
	_ground_col = Color(0.33, 0.58, 0.2).lerp(t.near_color, 0.12)
	_dry_col = Color(0.55, 0.62, 0.26)
	_road_col = t.near_color.lerp(Color(0.46, 0.33, 0.22), 0.6)
	_mount_col = t.sky_bottom.lerp(Color(0.33, 0.38, 0.48), 0.75)
	_mesa_col = t.sky_bottom.lerp(t.far_color.darkened(0.25), 0.8)
	_forest_col = Color(0.14, 0.26, 0.13).lerp(t.sky_bottom, 0.15)
	if _is_dry():
		_ground_col = t.near_color.lerp(Color(0.62, 0.5, 0.33), 0.4)
		_dry_col = _ground_col.lightened(0.12)
	if t.biome == &"navidad" or t.biome == &"nieve":
		_ground_col = Color(0.88, 0.9, 0.95)
		_dry_col = Color(0.8, 0.84, 0.9)
	if t.biome == &"otono":
		_dry_col = Color(0.62, 0.42, 0.18)
	if _night:
		# De noche la pista se aclara un poco para que se lea el camino.
		_road_col = _road_col.lightened(0.22)


func _is_dry() -> bool:
	var b := track_data.biome
	return b == &"desierto" or b == &"volcan" or b == &"luna" or b == &"piramide"


func _is_snowy() -> bool:
	return track_data.biome == &"navidad" or track_data.biome == &"nieve"


static func _mat(c: Color, rough: float = 0.85, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _vmat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	return m


## Material con colores de vértice + textura de ruido proyectada (triplanar): da grano a la tierra y al pasto
## sin necesitar UVs. `scale` estira el ruido (p. ej. surcos de neumático a lo largo de la pista).
static func _detail_mat(scale: Vector3, freq: float, low: float, bump: float) -> StandardMaterial3D:
	var m := _vmat()
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = freq
	noise.fractal_octaves = 5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(low, low, low))
	ramp.set_color(1, Color.WHITE)
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = ramp
	m.albedo_texture = tex
	var ntex := NoiseTexture2D.new()
	ntex.width = 512
	ntex.height = 512
	ntex.seamless = true
	ntex.as_normal_map = true
	ntex.bump_strength = bump
	ntex.noise = noise
	m.normal_enabled = true
	m.normal_texture = ntex
	m.normal_scale = 0.8
	m.uv1_triplanar = true
	m.uv1_scale = scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _p(v: Vector2) -> Vector3:
	return Vector3(v.x * S, -v.y * S, 0.0)


# --- Cielo, luz y niebla ----------------------------------------------------

func _build_environment() -> void:
	var t := track_data
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = t.sky_top.darkened(0.05)
	sky_mat.sky_horizon_color = t.sky_bottom.lerp(t.sky_top, 0.25).darkened(0.08)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = t.sky_bottom.darkened(0.5)
	sky_mat.sky_curve = 0.1
	sky_mat.sun_angle_max = 6.0
	sky_mat.sky_energy_multiplier = 0.85
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42 if _night else 0.32
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.86
	env.tonemap_white = 1.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	env.adjustment_contrast = 1.1
	# Brillo muy suave: solo resplandece lo que emite luz (nitros, letras, banderolas).
	env.glow_enabled = true
	env.glow_intensity = 0.15
	env.glow_strength = 0.8
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	# Bruma ligera y de un tono más oscuro: a lo lejos el campo ya no se ve lavado.
	env.fog_enabled = true
	env.fog_light_color = sky_mat.sky_horizon_color.darkened(0.15)
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34.0, -40.0, 0.0)
	sun.light_color = Color(0.7, 0.78, 1.0) if _night else Color(1.0, 0.92, 0.78)
	sun.light_energy = 0.45 if _night else 0.95
	sun.shadow_enabled = true
	sun.shadow_blur = 1.8
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	# Luz de relleno fría desde el lado opuesto: las sombras no quedan negras.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20.0, 150.0, 0.0)
	fill.light_color = t.sky_top.lerp(Color(0.6, 0.7, 1.0), 0.5)
	fill.light_energy = 0.12 if _night else 0.15
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY   # sin segundo "sol" en el cielo
	add_child(fill)


# --- Altura del terreno (pista + valle) -------------------------------------

## Media del perfil cada 1 m (suaviza saltos y huecos para el valle de los lados). Se calcula una vez.
func _build_smooth_cache() -> void:
	var pts: PackedVector2Array = track.points
	if pts.size() < 2:
		return
	_smooth_x0 = pts[0].x - 1000.0
	var x1 := pts[pts.size() - 1].x + 1000.0
	var n := int((x1 - _smooth_x0) / 100.0) + 2
	_smooth_cache.resize(n)
	for i in n:
		var x := _smooth_x0 + i * 100.0
		var acc := 0.0
		for k in range(-4, 5):
			acc += track.ground_y_at(x + k * 120.0)
		_smooth_cache[i] = acc / 9.0


func _smooth_ground(x: float) -> float:
	if _smooth_cache.is_empty():
		return track.ground_y_at(x)
	var f := clampf((x - _smooth_x0) / 100.0, 0.0, _smooth_cache.size() - 1.001)
	var i := int(f)
	return lerpf(_smooth_cache[i], _smooth_cache[i + 1], f - i)


## Altura 3D (m) del suelo en x (px del juego) y z (m a lo ancho). Dentro de la pista = perfil real.
func _terrain_y(x: float, z: float) -> float:
	var road_y := -track.ground_y_at(x) * S
	var az := absf(z)
	if az <= ROAD_HALF + 0.01:
		return road_y
	# Fuera de la pista: lomas suaves con ruido natural, que suben poco a poco hacia las montañas.
	var smooth_y := -_smooth_ground(x) * S
	var d := az - ROAD_HALF
	var rise := clampf(d / 60.0, 0.0, 1.0)
	var hills := _tnoise.get_noise_2d(x * S, z) * clampf((d - 1.0) / 12.0, 0.0, 1.0) * (2.0 + rise * 6.0)
	return lerpf(road_y, smooth_y, clampf((d - 1.2) / 7.0, 0.0, 1.0)) + rise * rise * 18.0 + hills - 0.05


## Color del campo en un punto: verde con manchas más secas, más oscuro hacia el bosque y tierra junto a la pista.
func _land_color(xm: float, z: float) -> Color:
	var az := absf(z)
	var patch := _cnoise.get_noise_2d(xm, z) * 0.5 + 0.5
	var fine := _cnoise.get_noise_2d(xm * 4.0, z * 4.0) * 0.5 + 0.5
	var c := _ground_col.lerp(_dry_col, smoothstep(0.55, 0.85, patch) * 0.7)
	c = c.darkened((fine - 0.5) * 0.18)
	c = c.lerp(_forest_col, clampf((az - ROAD_HALF - 20.0) / 70.0, 0.0, 0.45))
	var edge := 1.0 - smoothstep(ROAD_HALF + 0.3, ROAD_HALF + 2.4, az)
	return c.lerp(_road_col.darkened(0.1), edge * 0.8)


# --- Suelo: pista con volumen + valle a los lados ---------------------------

func _build_ground() -> void:
	var pts: PackedVector2Array = track.points
	if pts.size() < 2:
		return
	var xs: Array[float] = []
	var last_x := -INF
	for p in pts:
		if p.x - last_x >= 40.0:
			xs.append(p.x)
			last_x = p.x
	var R := ROAD_HALF
	# Más columnas cerca de la pista (donde se ve el detalle) y menos lejos.
	var side_d: Array[float] = [0.6, 1.4, 2.4, 3.6, 5.2, 7.2, 9.6, 12.5, 16.0, 20.0, 25.0, 31.0, 38.0, 46.0, 56.0, 68.0, 80.0, VALLEY_HALF - R]
	var zs: Array[float] = []
	for k in range(side_d.size() - 1, -1, -1):
		zs.append(-(R + side_d[k]))
	zs.append_array([-R, -R * 0.7, -R * 0.4, -R * 0.15, R * 0.15, R * 0.4, R * 0.7, R])
	for d in side_d:
		zs.append(R + d)
	var i_left := zs.find(-R)
	var i_right := zs.find(R)
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var land := SurfaceTool.new()
	land.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array = []
	var gcol: Array = []
	for x in xs:
		var row: Array = []
		var crow: Array = []
		for z in zs:
			row.append(Vector3(x * S, _terrain_y(x, z), z))
			var az := absf(z)
			if az <= R + 0.01:
				# Trazadas más oscuras y compactas, tierra suelta en el centro y en los bordes.
				var rut := exp(-pow((az - R * 0.45) / (R * 0.18), 2.0))
				var rc := _road_col.darkened(0.12 * rut + (_cnoise.get_noise_2d(x * S * 2.0, z) * 0.04))
				# Tierra mojada y oscura alrededor de los charcos de lodo.
				crow.append(rc.lerp(Color(0.25, 0.17, 0.1), _mud_wet(x) * 0.65))
			else:
				crow.append(_land_color(x * S, z))
		grid.append(row)
		gcol.append(crow)
	for i in grid.size() - 1:
		for j in zs.size() - 1:
			var on_road := j >= i_left and j < i_right
			var st := road if on_road else land
			_quad4(st, grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1],
				gcol[i][j], gcol[i + 1][j], gcol[i + 1][j + 1], gcol[i][j + 1])
	# Taludes: la pista se ve como un bloque de tierra (útil en saltos y huecos).
	var dirt := _road_col.darkened(0.35)
	for i in grid.size() - 1:
		for side in [i_left, i_right]:
			var a: Vector3 = grid[i][side]
			var b: Vector3 = grid[i + 1][side]
			var a2 := a - Vector3(0, SKIRT, 0)
			var b2 := b - Vector3(0, SKIRT, 0)
			if side == i_left:
				_quad(road, a2, b2, b, a, dirt)
			else:
				_quad(road, a, b, b2, a2, dirt)
	# index() une los vértices compartidos: las normales salen suaves y el terreno deja de verse "a cuadros".
	road.index()
	road.generate_normals()
	var rmi := MeshInstance3D.new()
	rmi.mesh = road.commit()
	# Ruido estirado a lo largo de X: parecen surcos de neumáticos.
	rmi.material_override = _detail_mat(Vector3(0.08, 0.5, 1.2), 0.02, 0.6, 7.0)
	add_child(rmi)
	land.index()
	land.generate_normals()
	var lmi := MeshInstance3D.new()
	lmi.mesh = land.commit()
	lmi.material_override = _detail_mat(Vector3(0.7, 0.7, 0.7), 0.06, 0.7, 5.0)
	add_child(lmi)
	_build_curbs(xs)


func _build_curbs(xs: Array[float]) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in xs.size() - 1:
		var y0 := -track.ground_y_at(xs[i]) * S + 0.02
		var y1 := -track.ground_y_at(xs[i + 1]) * S + 0.02
		var col := Color(0.85, 0.85, 0.82) if int(i / 3.0) % 2 == 0 else Color(0.7, 0.14, 0.1)
		for z in [-ROAD_HALF, ROAD_HALF - 0.45]:
			var a := Vector3(xs[i] * S, y0, z)
			var b := Vector3(xs[i + 1] * S, y1, z)
			_quad(st, a, b, b + Vector3(0, 0, 0.45), a + Vector3(0, 0, 0.45), col)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _vmat()
	add_child(mi)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)


static func _quad4(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	for v in [[a, ca], [b, cb], [c, cc], [a, ca], [c, cc], [d, cd]]:
		st.set_color(v[1])
		st.add_vertex(v[0])


static func _noise(x: float, z: float) -> float:
	return sin(x * 0.37 + z * 0.11) * 0.5 + sin(x * 0.13 - z * 0.29 + 1.7) * 0.35 + sin(x * 0.91 + z * 0.53) * 0.15


## Rutas altas, puentes y rampas que no forman parte del perfil principal: se extruyen tal cual su colisión.
func _build_extra_bodies() -> void:
	var wood := _detail_mat(Vector3(1.5, 0.12, 1.5), 0.05, 0.7, 4.0)
	wood.vertex_color_use_as_albedo = false
	wood.albedo_color = Color(0.5, 0.34, 0.2)
	for body in _all_static(track):
		if body.get_parent() is TerrainChunk or body is TerrainChunk:
			continue
		for child in body.get_children():
			if child is CollisionShape2D and child.shape is RectangleShape2D:
				var r: RectangleShape2D = child.shape
				var box := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(r.size.x * S, r.size.y * S, ROAD_HALF * 2.0)
				box.mesh = bm
				box.material_override = wood
				var xf: Transform2D = child.global_transform
				box.position = _p(xf.origin)
				box.rotation.z = -xf.get_rotation()
				add_child(box)


func _all_static(n: Node) -> Array[StaticBody2D]:
	var out: Array[StaticBody2D] = []
	for c in n.get_children():
		if c is StaticBody2D:
			out.append(c)
		out.append_array(_all_static(c))
	return out


## Las pozas del 2D se ven en 3D como charcos de LODO dentro del hoyo de la pista (no agua que sale de la nada):
## superficie marrón brillante y mojada, ondas lentas, borde irregular y barro salpicado alrededor.
func _build_water() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 mud_color = vec3(0.30, 0.2, 0.12);
uniform float half_width = 6.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	float t = TIME * 0.25;
	float a = n(p * 1.3 + vec2(t, t * 0.6));
	float b = n(p * 3.1 - vec2(t * 0.8, t));
	float blot = n(p * 0.45);
	vec3 col = mix(mud_color * 0.75, mud_color * 1.25, blot);
	col = mix(col, mud_color * 0.6, smoothstep(0.55, 0.8, b) * 0.4);
	ALBEDO = col;
	ROUGHNESS = mix(0.12, 0.45, blot);
	METALLIC = 0.0;
	NORMAL_MAP = normalize(vec3((a - 0.5) * 0.35 + (b - 0.5) * 0.2, (b - 0.5) * 0.35, 1.0)) * 0.5 + 0.5;
	// Borde irregular: no es un rectángulo perfecto.
	float edge = half_width - abs(wp.z) - (n(vec2(wp.x * 1.7, sign(wp.z))) - 0.5) * 1.2;
	ALPHA = smoothstep(-0.2, 0.4, edge);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
"""
	var mud := ShaderMaterial.new()
	mud.shader = sh
	mud.set_shader_parameter("mud_color", Vector3(0.32, 0.21, 0.12) if not _is_snowy() else Vector3(0.36, 0.3, 0.26))
	mud.set_shader_parameter("half_width", ROAD_HALF + 0.3)
	var splat_xf: Array[Transform3D] = []
	var splat_col: Array[Color] = []
	for pool in track.geometry.pools:
		var x0 := float(pool.x0)
		var x1 := float(pool.x1)
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2((x1 - x0) * S + 0.6, ROAD_HALF * 2.0 + 1.2)
		pm.subdivide_width = 8
		mi.mesh = pm
		mi.material_override = mud
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3((x0 + x1) * 0.5 * S, -float(pool.y) * S, 0.0)
		add_child(mi)
		# Manchas de barro salpicado a la entrada y salida del charco.
		for k in 40:
			var px := lerpf(x0 - 500.0, x1 + 500.0, _rng.randf())
			if px > x0 and px < x1:
				continue
			var z := _rng.randf_range(-ROAD_HALF + 0.3, ROAD_HALF - 0.3)
			var s := _rng.randf_range(0.25, 0.9)
			var y := -track.ground_y_at(px) * S + 0.015
			var ang := -TrackProfile.slope_angle_at(track.points, px, 30.0)
			splat_xf.append(Transform3D(Basis(Vector3.BACK, ang) * Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * 1.4, 0.04, s)), Vector3(px * S, y, z)))
			splat_col.append(Color(0.24, 0.16, 0.09).lightened(_rng.randf_range(0.0, 0.1)))
	if not splat_xf.is_empty():
		var sm := _mat(Color.WHITE, 0.2)
		sm.vertex_color_use_as_albedo = true
		_multimesh(_lumpy(61, 0.35, 10, 4), splat_xf, splat_col, sm, false)


## ¿Está x (px) dentro o junto a un charco de lodo? 0 = lejos, 1 = dentro (para oscurecer la tierra mojada).
func _mud_wet(x: float) -> float:
	var w := 0.0
	for pool in track.geometry.pools:
		var d := maxf(float(pool.x0) - x, x - float(pool.x1))
		w = maxf(w, 1.0 - clampf(d / 700.0, 0.0, 1.0))
	return w


# --- Montañas y nubes -------------------------------------------------------

## Cordilleras como relieve continuo (ruido "ridged": crestas y valles reales), en tres capas a cada lado.
## El color sale de la altura y de la pendiente (bosque → roca → nieve); sombreado suave.
func _build_mountains() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 5
	noise.fractal_gain = 0.5
	noise.frequency = 0.0055
	var px0 := track.points[0].x
	var px1 := track.points[track.points.size() - 1].x
	var x0 := px0 * S - 250.0
	var x1 := px1 * S + 250.0
	var base := -_smooth_ground(px0) * S
	var dry := _is_dry()
	var rock := Color(0.36, 0.34, 0.32).lerp(_mesa_col, 0.3)
	if dry:
		rock = _mesa_col.lerp(Color(0.6, 0.4, 0.28), 0.4)
	var snow := Color(0.9, 0.92, 0.96)
	var haze := track_data.sky_bottom.lerp(track_data.sky_top, 0.3).darkened(0.1)
	var layers := [
		{"z0": 92.0, "z1": 175.0, "h": 34.0, "low": _forest_col, "snow": 2.0, "fade": 0.04, "step": 4.0},
		{"z0": 165.0, "z1": 280.0, "h": 85.0, "low": _forest_col.darkened(0.05), "snow": 0.72, "fade": 0.12, "step": 6.0},
		{"z0": 270.0, "z1": 460.0, "h": 165.0, "low": _mount_col.lerp(_forest_col, 0.4), "snow": 0.55, "fade": 0.25, "step": 9.0},
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 16
	for side in [-1.0, 1.0]:
		for li in layers.size():
			var L: Dictionary = layers[li]
			var h_max: float = L.h
			var cols := int((x1 - x0) / float(L.step)) + 1
			var P: Array = []
			var H: Array = []
			for i in cols:
				var x := x0 + i * float(L.step)
				var gx := clampf(x / S, px0, px1)
				var y0 := minf(-_smooth_ground(gx) * S, base) - 6.0
				var prow: Array = []
				var hrow: Array = []
				for j in rows:
					var t := float(j) / float(rows - 1)
					var z: float = side * lerpf(L.z0, L.z1, t)
					var env := pow(sin(t * PI), 0.7)
					var n := noise.get_noise_2d(x, z + li * 937.0) * 0.5 + 0.5
					var big := noise.get_noise_2d(x * 0.25, z * 0.25 + 400.0 + li * 211.0) * 0.5 + 0.5
					var rel := clampf(env * (0.25 + 0.75 * n * n) * (0.55 + 0.7 * big), 0.0, 1.2)
					prow.append(Vector3(x, y0 + rel * h_max, z))
					hrow.append(rel)
				P.append(prow)
				H.append(hrow)
			var C: Array = []
			for i in cols:
				var crow: Array = []
				for j in rows:
					var rel: float = H[i][j]
					var p: Vector3 = P[i][j]
					var pn: Vector3 = P[mini(i + 1, cols - 1)][j]
					var pz: Vector3 = P[i][mini(j + 1, rows - 1)]
					var slope := clampf((absf(pn.y - p.y) / float(L.step) + absf(pz.y - p.y) / absf(pz.z - p.z + 0.001)) * 0.8, 0.0, 1.0)
					var c: Color = (L.low as Color).lerp(rock, clampf(rel * 1.6 - 0.25 + slope * 0.9, 0.0, 1.0))
					if not dry and rel > float(L.snow) - slope * 0.25:
						c = c.lerp(snow, clampf((rel - float(L.snow)) * 6.0 + 0.5 - slope * 0.6, 0.0, 1.0))
					c = c.lerp(haze, float(L.fade))
					crow.append(c)
				C.append(crow)
			for i in cols - 1:
				for j in rows - 1:
					if side > 0.0:
						_quad4(st, P[i][j], P[i + 1][j], P[i + 1][j + 1], P[i][j + 1], C[i][j], C[i + 1][j], C[i + 1][j + 1], C[i][j + 1])
					else:
						_quad4(st, P[i][j], P[i][j + 1], P[i + 1][j + 1], P[i + 1][j], C[i][j], C[i][j + 1], C[i + 1][j + 1], C[i + 1][j])
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _detail_mat(Vector3(0.04, 0.08, 0.04), 0.05, 0.7, 5.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Nubes: grupos de esferas deformadas (bordes irregulares), repartidas a lo largo de la pista.
func _build_clouds() -> void:
	var b := track_data.biome
	if b == &"luna" or b == &"cavernas":
		return
	var xfs: Array[Transform3D] = []
	var cols: Array[Color] = []
	var base_col := Color(0.95, 0.95, 0.97) if not _night else track_data.sky_top.lerp(Color(0.45, 0.48, 0.6), 0.5)
	var x := track.points[0].x * S - 120.0
	var x1 := track.points[track.points.size() - 1].x * S + 120.0
	var y0 := -_smooth_ground(track.points[0].x) * S
	while x < x1:
		x += _rng.randf_range(45.0, 95.0)
		var c := Vector3(x, y0 + _rng.randf_range(55.0, 95.0), _rng.randf_range(-280.0, 280.0))
		if absf(c.z) < 30.0:
			c.z += 60.0 * signf(c.z + 0.01)
		for i in _rng.randi_range(5, 9):
			var r := _rng.randf_range(5.0, 11.0)
			var off := Vector3(_rng.randf_range(-14.0, 14.0), _rng.randf_range(-1.5, 3.5), _rng.randf_range(-7.0, 7.0))
			xfs.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(r * 1.4, r * 0.6, r)), c + off))
			cols.append(base_col.darkened(_rng.randf_range(0.0, 0.1) + (0.12 if off.y < 0.0 else 0.0)))
	var m := _mat(Color.WHITE, 1.0)
	m.vertex_color_use_as_albedo = true
	m.emission_enabled = true
	m.emission = base_col * 0.25
	_multimesh(_lumpy(11, 0.25, 14, 8), xfs, cols, m, false)


# --- Mallas orgánicas -------------------------------------------------------

static var _mesh_cache: Dictionary = {}


## Esfera deformada con ruido: copas de árbol, arbustos, rocas y nubes con forma irregular, no de bola perfecta.
static func _lumpy(seed: int, amount: float, segs: int = 12, rings: int = 7, flat_bottom: float = 0.0) -> ArrayMesh:
	var key := "lumpy_%d_%.2f_%d_%d_%.2f" % [seed, amount, segs, rings, flat_bottom]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = segs
	sph.rings = rings
	var arr := sph.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.9
	n.fractal_octaves = 2
	for i in verts.size():
		var v := verts[i]
		var k := 1.0 + n.get_noise_3dv(v * 1.7) * amount * 2.0
		v *= k
		if flat_bottom > 0.0 and v.y < 0.0:
			v.y *= 1.0 - flat_bottom
		verts[i] = v
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = null
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	st.create_from_arrays(arr, Mesh.PRIMITIVE_TRIANGLES)
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


## Piso de un pino: cono con el borde en picos (ramas) que cuelgan, y la parte de abajo más oscura.
static func _pine_tier() -> ArrayMesh:
	if _mesh_cache.has("pine"):
		return _mesh_cache["pine"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 22
	var apex := Vector3(0, 1.0, 0)
	var under := Vector3(0, 0.12, 0)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var r0 := 1.0 if i % 2 == 0 else 0.68
		var r1 := 1.0 if (i + 1) % 2 == 0 else 0.68
		var p0 := Vector3(cos(a0) * r0, -0.12 if i % 2 == 0 else 0.06, sin(a0) * r0)
		var p1 := Vector3(cos(a1) * r1, -0.12 if (i + 1) % 2 == 0 else 0.06, sin(a1) * r1)
		st.set_color(Color(0.78, 0.8, 0.78))
		st.add_vertex(p0)
		st.set_color(Color(1.1, 1.12, 1.05))
		st.add_vertex(apex)
		st.set_color(Color(0.78, 0.8, 0.78))
		st.add_vertex(p1)
		st.set_color(Color(0.45, 0.45, 0.45))
		st.add_vertex(p1)
		st.add_vertex(under)
		st.add_vertex(p0)
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache["pine"] = mesh
	return mesh


## Mata de pasto: muchas hojas finas que se curvan, oscuras abajo y claras en la punta.
static func _grass_mesh() -> ArrayMesh:
	if _mesh_cache.has("grass"):
		return _mesh_cache["grass"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 9:
		var a := TAU * i / 9.0 + rng.randf() * 0.5
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x) * rng.randf_range(0.025, 0.04)
		var h := rng.randf_range(0.35, 0.7)
		var lean := rng.randf_range(0.08, 0.28)
		var base := dir * rng.randf_range(0.0, 0.08)
		var mid := base + dir * lean * 0.4 + Vector3(0, h * 0.55, 0)
		var tip := base + dir * lean + Vector3(0, h, 0)
		var lo := Color(0.55, 0.55, 0.5)
		var mi := Color(0.85, 0.85, 0.8)
		var hi := Color(1.15, 1.15, 1.0)
		# Dos tramos por hoja: se dobla.
		for tri in [[base - side, lo], [base + side, lo], [mid + side * 0.6, mi],
				[base - side, lo], [mid + side * 0.6, mi], [mid - side * 0.6, mi],
				[mid - side * 0.6, mi], [mid + side * 0.6, mi], [tip, hi]]:
			st.set_color(tri[1])
			st.set_normal(Vector3.UP)
			st.add_vertex(tri[0])
	var mesh := st.commit()
	_mesh_cache["grass"] = mesh
	return mesh


## Pasto que se mece con el viento (sombreador ligero, funciona en el renderizador Compatibility).
static func _grass_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float sway = 0.07;
void vertex() {
	float h = max(VERTEX.y, 0.0);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float s = sin(TIME * 1.7 + w.x * 0.35 + w.z * 0.22) + 0.45 * sin(TIME * 3.3 + w.x * 1.1 - w.z * 0.7);
	VERTEX.x += s * sway * h;
	VERTEX.z += s * sway * 0.45 * h;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
	BACKLIGHT = vec3(0.25);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


func _multimesh(mesh: Mesh, xfs: Array[Transform3D], cols: Array[Color], mat: Material, shadows: bool = true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cols.is_empty()
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		if not cols.is_empty():
			mm.set_instance_color(i, cols[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _vcol_mat(rough: float = 0.9) -> StandardMaterial3D:
	var m := _mat(Color.WHITE, rough)
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


# --- Árboles ----------------------------------------------------------------

func _leaf_color() -> Color:
	match track_data.biome:
		&"otono":
			return Color(0.72, 0.36, 0.12)
		&"sakura":
			return Color(0.92, 0.6, 0.72)
		&"nieve", &"navidad":
			return Color(0.13, 0.25, 0.19)
		&"halloween":
			return Color(0.24, 0.18, 0.22)
	if _is_dry() or track_data.biome == &"oceano" or track_data.biome == &"sabana":
		return Color(0.33, 0.42, 0.18)
	return Color(0.16, 0.32, 0.13)


## Árboles con forma: tronco que se estrecha y se inclina, ramas, copa hecha de varias masas irregulares
## (más oscuras abajo, más claras arriba), y pinos de varios pisos con ramas en picos.
func _build_trees() -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.09
	trunk.bottom_radius = 0.2
	trunk.height = 1.0
	trunk.radial_segments = 8
	trunk.rings = 2
	var branch := CylinderMesh.new()
	branch.top_radius = 0.03
	branch.bottom_radius = 0.07
	branch.height = 1.0
	branch.radial_segments = 5
	var blobs: Array[ArrayMesh] = [_lumpy(3, 0.22, 12, 7, 0.25), _lumpy(17, 0.28, 12, 7, 0.25), _lumpy(29, 0.2, 12, 7, 0.25)]
	var trunks: Array[Transform3D] = []
	var branches: Array[Transform3D] = []
	var blob_xf: Array = [[], [], []]
	var blob_col: Array = [[], [], []]
	var pines: Array[Transform3D] = []
	var pine_cols: Array[Color] = []
	var b := track_data.biome
	var pine_bias := 0.85 if (_is_snowy() or b == &"noche" or b == &"halloween") else 0.4
	if b == &"sakura" or b == &"otono" or _is_dry():
		pine_bias = 0.08
	var leaf := _leaf_color()
	var step := Vector2(600.0, 1300.0) if _is_dry() else Vector2(110.0, 320.0)
	var x := track.points[0].x
	var x1 := track.points[track.points.size() - 1].x
	while x < x1:
		x += _rng.randf_range(step.x, step.y)
		for side in [-1.0, 1.0]:
			# Grupos de 1-3 árboles juntos (como en un bosque real), no en fila.
			var cz: float = side * _rng.randf_range(ROAD_HALF + 6.0, ROAD_HALF + 80.0)
			for k in _rng.randi_range(1, 3):
				var tx := x + _rng.randf_range(-250.0, 250.0)
				var z := cz + _rng.randf_range(-4.0, 4.0)
				if absf(z) < ROAD_HALF + 4.0:
					continue
				var y := _terrain_y(tx, z) - 0.15
				var s := _rng.randf_range(0.8, 1.6)
				var root := Vector3(tx * S, y, z)
				var tilt := Basis(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized(), _rng.randf_range(0.0, 0.08))
				var spin := Basis(Vector3.UP, _rng.randf() * TAU)
				var col := leaf.lerp(leaf.lightened(0.15), _rng.randf()).darkened(_rng.randf_range(0.0, 0.12))
				if _rng.randf() < pine_bias:
					var th := 1.4 * s
					trunks.append(Transform3D(tilt * spin * Basis.from_scale(Vector3(s, th, s)), root + Vector3(0, th * 0.5, 0)))
					var tiers := _rng.randi_range(4, 5)
					for t in tiers:
						var f := float(t) / float(tiers)
						var r := lerpf(1.6, 0.45, f) * s
						var hh := lerpf(1.6, 1.0, f) * s
						var yy := (0.9 + f * 3.6) * s
						pines.append(Transform3D(tilt * spin.rotated(Vector3.UP, t * 0.7) * Basis.from_scale(Vector3(r, hh, r)), root + tilt * Vector3(0, yy, 0)))
						pine_cols.append(col.lightened(f * 0.08))
				else:
					var th := 2.2 * s
					trunks.append(Transform3D(tilt * spin * Basis.from_scale(Vector3(s * 1.1, th, s * 1.1)), root + Vector3(0, th * 0.5, 0)))
					var top := root + tilt * Vector3(0, th * 0.92, 0)
					# Dos o tres ramas que salen del tronco hacia la copa.
					for r in 3:
						var dir := (spin * Vector3(cos(r * 2.1), 1.3, sin(r * 2.1))).normalized()
						var length := 1.1 * s
						var bb := _basis_along(dir) * Basis.from_scale(Vector3(s, length, s))
						branches.append(Transform3D(bb, top - Vector3(0, 0.4 * s, 0) + dir * length * 0.5))
					var crown := top + Vector3(0, 1.0 * s, 0)
					var lumps := _rng.randi_range(4, 7)
					for l in lumps:
						var a := TAU * l / lumps + _rng.randf() * 0.6
						var rad := _rng.randf_range(0.5, 1.1) * s
						var off := Vector3(cos(a) * rad, _rng.randf_range(-0.5, 0.9) * s, sin(a) * rad)
						var bs := _rng.randf_range(0.9, 1.4) * s
						var v := _rng.randi_range(0, 2)
						(blob_xf[v] as Array).append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(bs, bs * 0.85, bs)), crown + off))
						# Abajo más oscuro, arriba más claro: da volumen sin texturas.
						(blob_col[v] as Array).append(col.darkened(0.18 - clampf(off.y / s, -0.5, 0.9) * 0.2))
					var v0 := _rng.randi_range(0, 2)
					(blob_xf[v0] as Array).append(Transform3D(Basis.from_scale(Vector3(1.3, 1.1, 1.3) * s), crown + Vector3(0, 0.7 * s, 0)))
					(blob_col[v0] as Array).append(col.lightened(0.06))
	var bark := _detail_mat(Vector3(2.0, 0.4, 2.0), 0.08, 0.55, 6.0)
	bark.vertex_color_use_as_albedo = false
	bark.albedo_color = Color(0.3, 0.21, 0.14)
	_multimesh(trunk, trunks, [], bark)
	_multimesh(branch, branches, [], bark)
	var leaves := _detail_mat(Vector3(1.4, 1.4, 1.4), 0.12, 0.7, 6.0)
	leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	for v in 3:
		var xa: Array[Transform3D] = []
		xa.assign(blob_xf[v])
		var ca: Array[Color] = []
		ca.assign(blob_col[v])
		if not xa.is_empty():
			_multimesh(blobs[v], xa, ca, leaves)
	_multimesh(_pine_tier(), pines, pine_cols, leaves)


## Base cuya Y apunta en `dir` (para orientar ramas y piezas cilíndricas).
static func _basis_along(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var x := ref.cross(y).normalized()
	var z := x.cross(y)
	return Basis(x, y, z)


# --- Pasto, arbustos y rocas ------------------------------------------------

## Pasto denso junto a la pista, repartido en tramos que se ocultan lejos de la cámara (rendimiento).
func _build_grass() -> void:
	if _is_dry() or track_data.biome == &"luna" or track_data.biome == &"cavernas":
		return
	var mesh := _grass_mesh()
	var mat := _grass_material()
	var base := _ground_col.darkened(0.05)
	if _is_snowy():
		base = Color(0.55, 0.6, 0.5)
	var x0 := track.points[0].x
	var x1 := track.points[track.points.size() - 1].x
	var chunk_px := GRASS_CHUNK / S
	var cx := x0
	while cx < x1:
		var xfs: Array[Transform3D] = []
		var cols: Array[Color] = []
		var x := cx
		while x < minf(cx + chunk_px, x1):
			x += _rng.randf_range(10.0, 26.0)
			for side in [-1.0, 1.0]:
				# Más denso cerca de la pista; también matas sueltas más lejos.
				var z: float = side * (ROAD_HALF + 0.9 + pow(_rng.randf(), 2.2) * 26.0)
				var s := _rng.randf_range(0.7, 1.5)
				var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.8, 1.4), s))
				xfs.append(Transform3D(basis, Vector3(x * S + _rng.randf_range(-0.3, 0.3), _terrain_y(x, z) - 0.04, z)))
				var c := _land_color(x * S, z).lerp(base, 0.5)
				cols.append(c.lightened(_rng.randf_range(-0.08, 0.1)))
		if not xfs.is_empty():
			var mi := _multimesh(mesh, xfs, cols, mat, false)
			mi.visibility_range_end = 85.0
			mi.visibility_range_end_margin = 10.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		cx += chunk_px


func _build_rocks_and_bushes() -> void:
	var rock_xf: Array[Transform3D] = []
	var rock_col: Array[Color] = []
	var bush_xf: Array[Transform3D] = []
	var bush_col: Array[Color] = []
	var dry := _is_dry()
	var rock_base := Color(0.42, 0.4, 0.37).lerp(_road_col, 0.3)
	var x := track.points[0].x
	var x1 := track.points[track.points.size() - 1].x
	while x < x1:
		x += _rng.randf_range(90.0, 260.0)
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		var z: float = side * (ROAD_HALF + 1.6 + pow(_rng.randf(), 1.5) * 40.0)
		var y := _terrain_y(x, z)
		if dry or _rng.randf() < 0.35:
			var s := _rng.randf_range(0.2, 0.9) * (1.6 if dry else 1.0)
			rock_xf.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * 1.3, s * 0.7, s)), Vector3(x * S, y - s * 0.15, z)))
			rock_col.append(rock_base.lightened(_rng.randf_range(-0.1, 0.12)))
		else:
			var s := _rng.randf_range(0.4, 1.0)
			bush_xf.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * 1.2, s * 0.8, s * 1.2)), Vector3(x * S, y + s * 0.35, z)))
			bush_col.append(_leaf_color().lerp(_ground_col, 0.3).darkened(_rng.randf_range(0.0, 0.15)))
	var rm := _detail_mat(Vector3(1.5, 1.5, 1.5), 0.1, 0.55, 8.0)
	_multimesh(_lumpy(41, 0.3, 9, 5, 0.5), rock_xf, rock_col, rm)
	if not bush_xf.is_empty():
		var bm := _detail_mat(Vector3(1.6, 1.6, 1.6), 0.15, 0.65, 6.0)
		_multimesh(_lumpy(53, 0.3, 10, 6, 0.4), bush_xf, bush_col, bm)


## Pacas de heno redondas (o barreras de hormigón en ciudad / luna / fábrica) a los dos lados de la pista.
func _build_barriers() -> void:
	var b := track_data.biome
	var concrete := b == &"ciudad" or b == &"luna" or b == &"fabrica"
	var mesh: Mesh
	var unit: float
	var lift: float
	if concrete:
		var box := BoxMesh.new()
		box.size = Vector3(1.9, 0.75, 0.45)
		mesh = box
		unit = 1.95
		lift = 0.37
	else:
		var bale := CylinderMesh.new()
		bale.top_radius = 0.48
		bale.bottom_radius = 0.48
		bale.height = 1.0
		bale.radial_segments = 18
		mesh = bale
		unit = 1.05
		lift = 0.44
	var col := Color(0.66, 0.53, 0.28)
	if concrete:
		col = Color(0.62, 0.64, 0.68)
	elif _is_snowy():
		col = Color(0.85, 0.83, 0.76)
	var xfs: Array[Transform3D] = []
	var cols: Array[Color] = []
	var x := track.points[0].x + 300.0
	var x1 := track.points[track.points.size() - 1].x
	var unit_px := unit / S
	while x < x1:
		var n := _rng.randi_range(4, 8)
		for i in n:
			var px := x + i * unit_px
			if px > x1:
				break
			var ang := -TrackProfile.slope_angle_at(track.points, px, 40.0)
			for side in [-1.0, 1.0]:
				var z: float = side * (ROAD_HALF + 0.6 + _rng.randf_range(0.0, 0.15))
				var y := -track.ground_y_at(px) * S + lift - 0.05
				var basis := Basis(Vector3.BACK, ang) * Basis(Vector3.UP, _rng.randf_range(-0.06, 0.06))
				if not concrete:
					basis = basis * Basis(Vector3.BACK, PI * 0.5)   # rodando a lo largo de la pista
				xfs.append(Transform3D(basis, Vector3(px * S, y, z)))
				var c := col.darkened(_rng.randf_range(0.0, 0.14))
				if concrete and i % 2 == 1:
					c = Color(0.75, 0.18, 0.14)
				cols.append(c)
		x += n * unit_px + _rng.randf_range(400.0, 1100.0)
	var m := _detail_mat(Vector3(2.5, 2.5, 2.5), 0.15, 0.55, 8.0)
	_multimesh(mesh, xfs, cols, m)


# --- Decoración del circuito: cercas, banderas y torre ----------------------

## Cercas de madera por tramos detrás de las pacas, banderas de colores a lo largo de la pista y una
## torre de observación junto a la salida. Todo instanciado (MultiMesh) para que sea ligero.
func _build_props() -> void:
	var x0 := track.points[0].x
	var x1 := track.points[track.points.size() - 1].x
	var post := BoxMesh.new()
	post.size = Vector3(0.14, 1.2, 0.14)
	var rail := BoxMesh.new()
	rail.size = Vector3(1.0, 0.1, 0.05)
	var posts: Array[Transform3D] = []
	var rails: Array[Transform3D] = []
	var x := x0 + 200.0
	var spacing := 250.0   # 2.5 m entre postes
	while x < x1:
		var length := _rng.randf_range(2500.0, 6000.0)
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		var z: float = side * (ROAD_HALF + 2.6)
		var px := x
		var prev := Vector3.INF
		while px < minf(x + length, x1):
			var p := Vector3(px * S, _terrain_y(px, z), z)
			posts.append(Transform3D(Basis.IDENTITY, p + Vector3(0, 0.55, 0)))
			if prev != Vector3.INF:
				for hgt in [0.45, 0.9]:
					var a: Vector3 = prev + Vector3(0, hgt, 0)
					var b: Vector3 = p + Vector3(0, hgt, 0)
					var d := b - a
					var basis := Basis(Vector3.BACK, atan2(d.y, d.x)).scaled(Vector3(d.length(), 1, 1))
					rails.append(Transform3D(basis, (a + b) * 0.5))
			prev = p
			px += spacing
		x += length + _rng.randf_range(1500.0, 4000.0)
	var wood := _detail_mat(Vector3(1.5, 0.15, 1.5), 0.06, 0.65, 4.0)
	wood.vertex_color_use_as_albedo = false
	wood.albedo_color = Color(0.55, 0.37, 0.22)
	_multimesh(post, posts, [], wood)
	_multimesh(rail, rails, [], wood)
	# Banderas triangulares en mástiles: colores alegres, se agitan con el viento.
	var pole := CylinderMesh.new()
	pole.top_radius = 0.03
	pole.bottom_radius = 0.04
	pole.height = 3.2
	pole.radial_segments = 6
	var poles: Array[Transform3D] = []
	var flags: Array[Transform3D] = []
	var fcols: Array[Color] = []
	var palette := [Color(0.95, 0.25, 0.2), Color(1.0, 0.8, 0.15), Color(0.2, 0.55, 0.95), Color(0.6, 0.25, 0.85), Color(0.25, 0.8, 0.4)]
	x = x0 + 400.0
	var i := 0
	while x < x1:
		for side in [-1.0, 1.0]:
			var z: float = side * (ROAD_HALF + 1.4)
			var base := Vector3(x * S, -track.ground_y_at(x) * S, z)
			poles.append(Transform3D(Basis.IDENTITY, base + Vector3(0, 1.6, 0)))
			flags.append(Transform3D(Basis.IDENTITY, base + Vector3(0, 2.75, 0)))
			fcols.append(palette[i % palette.size()])
			i += 1
		x += _rng.randf_range(1800.0, 3200.0)
	_multimesh(pole, poles, [], _mat(Color(0.85, 0.85, 0.88), 0.4, 0.5))
	_multimesh(_flag_mesh(), flags, fcols, _flag_material(), false)
	_build_tower(x0 + 900.0, -(ROAD_HALF + 9.0))


static func _flag_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 6
	for c in cols:
		var u0 := float(c) / cols
		var u1 := float(c + 1) / cols
		var h0 := 0.45 * (1.0 - u0)
		var h1 := 0.45 * (1.0 - u1)
		var a := Vector3(-u0 * 1.1, h0, 0)
		var b := Vector3(-u1 * 1.1, h1, 0)
		var cc := Vector3(-u1 * 1.1, -h1, 0)
		var d := Vector3(-u0 * 1.1, -h0, 0)
		for v in [a, b, cc, a, cc, d]:
			st.set_normal(Vector3.BACK)
			st.set_uv(Vector2(-v.x / 1.1, 0))
			st.add_vertex(v)
	return st.commit()


static func _flag_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
void vertex() {
	float u = UV.x;
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	VERTEX.z += sin(TIME * 6.0 - u * 7.0 + w.x) * 0.12 * u;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.7;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


## Torre de observación de madera: cuatro patas con riostras, plataforma con baranda y techo a dos aguas.
func _build_tower(x: float, z: float) -> void:
	var g := Node3D.new()
	g.position = Vector3(x * S, _terrain_y(x, z) - 0.1, z)
	add_child(g)
	var wood := _detail_mat(Vector3(1.5, 0.15, 1.5), 0.06, 0.65, 4.0)
	wood.vertex_color_use_as_albedo = false
	wood.albedo_color = Color(0.5, 0.33, 0.2)
	var dark := _mat(Color(0.35, 0.22, 0.14), 0.9)
	var hgt := 6.0
	for lx in [-1.4, 1.4]:
		for lz in [-1.4, 1.4]:
			_limb(g, Vector3(lx * 1.15, 0, lz * 1.15), Vector3(lx, hgt, lz), 0.12, wood)
	for k in 2:
		var y := 1.8 + k * 2.2
		for s in [-1.0, 1.0]:
			_limb(g, Vector3(-1.4, y, s * 1.35), Vector3(1.4, y + 1.6, s * 1.35), 0.06, dark)
			_limb(g, Vector3(s * 1.35, y, -1.4), Vector3(s * 1.35, y + 1.6, 1.4), 0.06, dark)
	var deck := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(3.6, 0.2, 3.6)
	deck.mesh = dm
	deck.material_override = wood
	deck.position.y = hgt
	g.add_child(deck)
	for s in [-1.0, 1.0]:
		_limb(g, Vector3(-1.7, hgt + 0.9, s * 1.7), Vector3(1.7, hgt + 0.9, s * 1.7), 0.05, wood)
		_limb(g, Vector3(s * 1.7, hgt + 0.9, -1.7), Vector3(s * 1.7, hgt + 0.9, 1.7), 0.05, wood)
		for c in [-1.0, 1.0]:
			_limb(g, Vector3(s * 1.7, hgt, c * 1.7), Vector3(s * 1.7, hgt + 2.4, c * 1.7), 0.07, wood)
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(4.4, 1.3, 4.4)
	roof.mesh = pm
	roof.material_override = _mat(Color(0.62, 0.2, 0.55), 0.7)   # morado, como la interfaz
	roof.position.y = hgt + 3.05
	g.add_child(roof)
	# Escalera inclinada.
	for s in [-0.35, 0.35]:
		_limb(g, Vector3(2.9, 0, s), Vector3(1.5, hgt, s), 0.05, dark)
	for k in 9:
		var t := (k + 0.5) / 9.0
		var p := Vector3(2.9, 0, 0).lerp(Vector3(1.5, hgt, 0), t)
		_limb(g, p + Vector3(0, 0, -0.35), p + Vector3(0, 0, 0.35), 0.03, dark)


# --- Checkpoints, salida y meta ---------------------------------------------

func _build_gates() -> void:
	for cp in track.checkpoints:
		_gate(cp.global_position.x, Color(1.0, 0.78, 0.2), false)
	if track.finish_line != null:
		_gate(track.finish_line.global_position.x, Color(1, 1, 1), true)
	if track.start_gate != null:
		_gate(track.start_gate.global_position.x, Color(0.3, 0.85, 0.4), false)


func _gate(x: float, col: Color, checker: bool) -> void:
	var g := Node3D.new()
	g.position = Vector3(x * S, -track.ground_y_at(x) * S, 0.0)
	add_child(g)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.12
	pole.bottom_radius = 0.14
	pole.height = 6.6
	var pm := _mat(Color(0.8, 0.81, 0.85), 0.4, 0.6)
	for z in [-ROAD_HALF - 0.5, ROAD_HALF + 0.5]:
		var p := MeshInstance3D.new()
		p.mesh = pole
		p.material_override = pm
		p.position = Vector3(0, 3.3, z)
		g.add_child(p)
	# Banderola alta y fina: la cámara pasa por debajo sin taparse la vista en los saltos.
	var banner := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 0.6, ROAD_HALF * 2.0 + 1.0)
	banner.mesh = bm
	var mat := _mat(col, 0.5)
	if checker:
		var img := Image.create(16, 2, false, Image.FORMAT_RGB8)
		for ix in 16:
			for iy in 2:
				img.set_pixel(ix, iy, Color.WHITE if (ix + iy) % 2 == 0 else Color(0.08, 0.08, 0.1))
		mat.albedo_color = Color.WHITE
		mat.albedo_texture = ImageTexture.create_from_image(img)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	else:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 0.5
	banner.material_override = mat
	banner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	banner.position = Vector3(0, 6.3, 0)
	g.add_child(banner)


# --- Moto y piloto modelados en 3D ------------------------------------------

## Moto de motocross con volumen: chasis tubular, depósito y aletas redondeadas, asiento, guardabarros,
## escape curvo, horquilla doble, ruedas con tacos y radios. Piloto con casco, gafas, cuerpo y extremidades
## redondeadas (cápsulas) en postura de carrera. Coordenadas en m: x adelante, y arriba, z a la derecha.
func _make_bike(data: VehicleData, number: int, tag: String) -> Dictionary:
	var main := data.color_primary
	var dark := data.color_secondary
	var suit := data.color_rider
	var bike := Node3D.new()
	add_child(bike)
	var paint := _mat(main, 0.32, 0.05)
	paint.clearcoat_enabled = true
	var plastic := _mat(dark, 0.55)
	var white := _mat(Color(0.92, 0.92, 0.9), 0.5)
	var metal := _mat(Color(0.72, 0.74, 0.78), 0.28, 0.85)
	var frame_m := _mat(dark.darkened(0.3).lerp(Color(0.25, 0.25, 0.28), 0.5), 0.4, 0.6)
	var black := _mat(Color(0.06, 0.06, 0.07), 0.75)
	var engine_m := _mat(Color(0.35, 0.36, 0.4), 0.45, 0.7)

	# Chasis tubular (doble cuna).
	for z in [-0.07, 0.07]:
		_limb(bike, Vector3(0.36, 0.38, z * 0.5), Vector3(-0.08, -0.05, z), 0.028, frame_m)    # viga principal
		_limb(bike, Vector3(0.33, 0.3, z * 0.5), Vector3(0.12, -0.26, z), 0.026, frame_m)      # bajante
		_limb(bike, Vector3(0.12, -0.26, z), Vector3(-0.12, -0.2, z), 0.024, frame_m)          # cuna
		_limb(bike, Vector3(-0.08, 0.18, z), Vector3(-0.62, 0.26, z * 1.2), 0.02, frame_m)      # subchasis
	# Motor: bloque redondeado con aletas en la culata.
	_blob(bike, Vector3(0.04, -0.13, 0), Vector3(0.2, 0.15, 0.13), engine_m)
	_blob(bike, Vector3(0.16, 0.04, 0), Vector3(0.11, 0.12, 0.1), engine_m)
	for k in 4:
		_blob(bike, Vector3(0.16, 0.0 + k * 0.035, 0), Vector3(0.12, 0.008, 0.115), metal)
	_blob(bike, Vector3(-0.02, -0.14, 0.13), Vector3(0.1, 0.1, 0.03), metal)   # tapa del embrague
	# Carrocería con formas reales (perfiles laterales extruidos con bisel), como una moto de cross moderna.
	var graphic := _mat(main.lerp(Color.WHITE, 0.85), 0.4)
	var accent := _mat(dark.lerp(Color.BLACK, 0.35), 0.45)
	# Depósito y aletas del radiador que lo envuelven.
	_shell(bike, [Vector2(0.44, 0.44), Vector2(0.30, 0.42), Vector2(0.06, 0.36), Vector2(-0.04, 0.27), Vector2(0.02, 0.14), Vector2(0.20, 0.03), Vector2(0.36, 0.08), Vector2(0.46, 0.28)], 0.34, paint)
	_shell(bike, [Vector2(0.38, 0.16), Vector2(0.24, 0.07), Vector2(0.08, 0.15), Vector2(0.04, 0.22), Vector2(0.20, 0.24), Vector2(0.40, 0.28)], 0.355, graphic)   # franja
	_shell(bike, [Vector2(0.43, 0.40), Vector2(0.33, 0.39), Vector2(0.30, 0.33), Vector2(0.44, 0.33)], 0.36, accent)   # logotipo de la aleta
	for z in [-0.12, 0.12]:
		_blob(bike, Vector3(0.24, 0.13, z), Vector3(0.1, 0.12, 0.02), black)   # rejilla del radiador
	# Asiento largo y plano.
	_shell(bike, [Vector2(0.10, 0.40), Vector2(0.0, 0.41), Vector2(-0.55, 0.38), Vector2(-0.74, 0.39), Vector2(-0.76, 0.34), Vector2(-0.5, 0.32), Vector2(0.0, 0.34), Vector2(0.12, 0.36)], 0.22, black, 0.03)
	# Placas laterales con el número.
	_shell(bike, [Vector2(-0.16, 0.33), Vector2(-0.68, 0.33), Vector2(-0.64, 0.14), Vector2(-0.42, 0.06), Vector2(-0.14, 0.17)], 0.30, white)
	for z in [-1.0, 1.0]:
		var num := Label3D.new()
		num.text = str(number)
		num.font_size = 72
		num.pixel_size = 0.0032
		num.outline_size = 0
		num.modulate = Color(0.08, 0.08, 0.1)
		num.position = Vector3(-0.41, 0.2, 0.156 * z)
		num.rotation.y = 0.0 if z > 0 else PI
		bike.add_child(num)
	# Guardabarros trasero levantado (colín).
	_shell(bike, [Vector2(-0.52, 0.38), Vector2(-1.12, 0.50), Vector2(-1.17, 0.46), Vector2(-0.92, 0.36), Vector2(-0.62, 0.31)], 0.20, paint)
	# Placa frontal (número) delante del manillar.
	_shell(bike, [Vector2(0.49, 0.66), Vector2(0.44, 0.64), Vector2(0.41, 0.40), Vector2(0.45, 0.37), Vector2(0.52, 0.46)], 0.27, white)
	var fnum := Label3D.new()
	fnum.text = str(number)
	fnum.font_size = 64
	fnum.pixel_size = 0.0028
	fnum.outline_size = 0
	fnum.modulate = Color(0.08, 0.08, 0.1)
	fnum.position = Vector3(0.505, 0.52, 0)
	fnum.rotation = Vector3(0, PI * 0.5, -0.32)
	bike.add_child(fnum)
	# Cubrecárter y culata.
	_shell(bike, [Vector2(0.24, -0.20), Vector2(-0.14, -0.27), Vector2(-0.16, -0.30), Vector2(0.20, -0.30), Vector2(0.28, -0.24)], 0.2, accent, 0.015)
	_shell(bike, [Vector2(0.26, 0.12), Vector2(0.08, 0.12), Vector2(0.06, -0.02), Vector2(0.24, -0.04)], 0.17, engine_m, 0.02)
	# Manubrio con puños y protectores de manos.
	_limb(bike, Vector3(0.38, 0.6, -0.36), Vector3(0.38, 0.6, 0.36), 0.016, metal)
	for z in [-0.3, 0.3]:
		_limb(bike, Vector3(0.38, 0.6, z), Vector3(0.38, 0.6, z * 1.25), 0.024, black)
		_shell(bike, [Vector2(0.50, 0.64), Vector2(0.40, 0.66), Vector2(0.36, 0.60), Vector2(0.46, 0.56)], 0.06, paint, 0.012).position.z = z * 1.15
	_limb(bike, Vector3(0.37, 0.46, 0), Vector3(0.38, 0.6, 0), 0.025, metal)

	# Horquilla doble (barras) y basculante doble: se estiran hasta las ruedas cada fotograma.
	var fork := MeshInstance3D.new()
	var fm := CapsuleMesh.new()
	fm.radius = 0.035
	fm.height = 1.0
	fork.mesh = fm
	var gold := _mat(Color(0.86, 0.62, 0.2), 0.25, 0.9)
	fork.material_override = gold
	add_child(fork)
	var fork2 := MeshInstance3D.new()
	fork2.mesh = fm
	fork2.material_override = gold
	fork2.position = Vector3(0, 0, -0.18)
	fork.add_child(fork2)
	var swing := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(1.0, 0.06, 0.035)
	swing.mesh = sm
	swing.material_override = frame_m
	add_child(swing)
	var swing2 := MeshInstance3D.new()
	swing2.mesh = sm
	swing2.material_override = frame_m
	swing2.position = Vector3(0, 0, -0.24)
	swing.add_child(swing2)

	var rear := _wheel(main)
	var front := _wheel(main)
	# Guardabarros delantero en pico: va con la rueda (gira y sube con la suspensión).
	_shell(front, [Vector2(0.44, 0.37), Vector2(0.12, 0.44), Vector2(-0.16, 0.42), Vector2(-0.30, 0.35), Vector2(-0.12, 0.38), Vector2(0.14, 0.39), Vector2(0.42, 0.33)], 0.15, paint, 0.02)

	# Piloto: piernas fijas sobre los estribos, torso (con brazos y cabeza) que se inclina.
	var rider := Node3D.new()
	bike.add_child(rider)
	var suit_m := _mat(suit, 0.75)
	var pants := _mat(dark.lerp(Color(0.18, 0.18, 0.22), 0.4), 0.75)
	var boots := _mat(Color(0.85, 0.85, 0.85).lerp(dark, 0.3), 0.55)
	var gloves := _mat(Color(0.1, 0.1, 0.12), 0.7)
	for z in [-1.0, 1.0]:
		var hip := Vector3(-0.24, 0.44, 0.11 * z)
		var knee := Vector3(0.12, 0.38, 0.22 * z)
		var ankle := Vector3(-0.02, 0.0, 0.18 * z)
		_limb(rider, hip, knee, 0.075, pants)
		_limb(rider, knee, ankle, 0.06, pants)
		_blob(rider, knee + Vector3(0.03, 0.0, 0.02 * z), Vector3(0.07, 0.08, 0.06), _mat(dark, 0.5))   # rodillera
		_limb(rider, ankle + Vector3(0.0, 0.08, 0), ankle - Vector3(0.0, 0.03, 0), 0.065, boots)       # caña de la bota
		_blob(rider, ankle + Vector3(0.06, -0.05, 0), Vector3(0.12, 0.05, 0.055), boots)                # pie
	var torso := Node3D.new()
	torso.position = Vector3(-0.24, 0.46, 0)
	rider.add_child(torso)
	_limb(torso, Vector3(0.0, 0.02, 0), Vector3(0.2, 0.42, 0), 0.15, suit_m)               # cuerpo (jersey)
	_blob(torso, Vector3(0.12, 0.3, 0), Vector3(0.14, 0.16, 0.2), suit_m)                  # pecho / hombros
	_blob(torso, Vector3(0.0, 0.0, 0), Vector3(0.14, 0.1, 0.16), pants)                    # cadera
	var chest := _shell(torso, [Vector2(0.30, 0.48), Vector2(0.18, 0.50), Vector2(0.06, 0.30), Vector2(0.10, 0.16), Vector2(0.26, 0.20), Vector2(0.34, 0.36)], 0.38, _mat(suit.lerp(Color.WHITE, 0.7), 0.5), 0.04)   # peto
	chest.position.x = 0.02
	_shell(torso, [Vector2(0.12, 0.30), Vector2(0.02, 0.32), Vector2(-0.06, 0.18), Vector2(0.02, 0.12)], 0.24, _mat(main, 0.6), 0.03)   # franja del jersey en la espalda
	var back_num := Label3D.new()
	back_num.text = str(number)
	back_num.font_size = 80
	back_num.pixel_size = 0.0028
	back_num.outline_size = 10
	back_num.outline_modulate = Color(0.05, 0.05, 0.08)
	back_num.position = Vector3(-0.07, 0.26, 0)
	back_num.rotation = Vector3(0, -PI * 0.5, -0.45)
	torso.add_child(back_num)
	_limb(torso, Vector3(0.24, 0.46, 0), Vector3(0.28, 0.55, 0), 0.05, black)              # cuello
	var helmet_m := _mat(main.lightened(0.1), 0.2, 0.1)
	helmet_m.clearcoat_enabled = true
	var helmet := _blob(torso, Vector3(0.31, 0.66, 0), Vector3(0.15, 0.14, 0.13), helmet_m)
	_blob(helmet, Vector3(0.55, -0.45, 0), Vector3(0.45, 0.35, 0.6), helmet_m)              # mentonera (relativo al casco)
	_shell(torso, [Vector2(0.60, 0.72), Vector2(0.44, 0.80), Vector2(0.38, 0.79), Vector2(0.52, 0.70)], 0.22, _mat(dark, 0.45), 0.015)   # visera
	_blob(helmet, Vector3(0.78, 0.05, 0), Vector3(0.25, 0.26, 0.75), _mat(Color(0.12, 0.14, 0.2), 0.05, 0.6))   # gafas
	_blob(helmet, Vector3(0.0, 0.05, 0), Vector3(1.02, 0.2, 1.02), _mat(dark, 0.6))         # correa de las gafas
	var arm := Node3D.new()
	torso.add_child(arm)
	for z in [-1.0, 1.0]:
		var shoulder := Vector3(0.18, 0.4, 0.17 * z)
		var elbow := Vector3(0.36, 0.3, 0.34 * z)   # codos arriba y afuera (postura de ataque)
		var hand := Vector3(0.6, 0.14, 0.31 * z)
		_limb(arm, shoulder, elbow, 0.055, suit_m)
		_limb(arm, elbow, hand, 0.048, suit_m)
		_blob(arm, hand, Vector3(0.055, 0.05, 0.05), gloves)
		_blob(arm, elbow, Vector3(0.06, 0.06, 0.06), _mat(dark, 0.5))   # codera
	# Sombra de contacto suave bajo la moto (ayuda a ver la altura en los saltos).
	var blob := MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(2.0, 0.9)
	blob.mesh = bq
	blob.rotation.x = -PI * 0.5
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_texture = _blob_texture()
	bmat.albedo_color = Color(0, 0, 0, 0.45)
	blob.material_override = bmat
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blob)
	if tag != "":
		var lbl := Label3D.new()
		lbl.text = tag
		lbl.font_size = 48
		lbl.pixel_size = 0.006
		lbl.outline_size = 12
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.position = Vector3(0, 1.6, 0)
		bike.add_child(lbl)
	return {"bike": bike, "rear": rear, "front": front, "rider": rider, "torso": torso, "arm": arm, "fork": fork, "swing": swing, "blob": blob}


## Cápsula (extremidad, tubo) entre dos puntos.
func _limb(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	var length := maxf(a.distance_to(b), 0.001)
	cm.radius = r
	cm.height = length + r * 2.0
	cm.radial_segments = 12
	cm.rings = 4
	mi.mesh = cm
	mi.material_override = mat
	mi.transform = Transform3D(_basis_along(b - a), (a + b) * 0.5)
	parent.add_child(mi)
	return mi


## Pieza redondeada: esfera escalada a `radii` (depósito, aletas, casco, guantes...).
func _blob(parent: Node3D, pos: Vector3, radii: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 16
	sm.rings = 8
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.scale = radii
	parent.add_child(mi)
	return mi


static var _blob_tex: Texture2D = null


static func _blob_texture() -> Texture2D:
	# Imagen generada al momento: un GradientTexture2D se rellena de forma diferida y en los
	# primeros cuadros se veía como un círculo negro opaco (la "bola negra" en la llanta).
	if _blob_tex == null:
		var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
				img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0)))
		img.generate_mipmaps()
		_blob_tex = ImageTexture.create_from_image(img)
	return _blob_tex


## Coloca un modelo de moto según el estado 2D (posiciones en px, ángulos en rad).
## z = carril; yaw = giro hacia el carril; roll = inclinación lateral al girar (pivota sobre el suelo).
func _pose_bike(b: Dictionary, pos: Vector2, rot: float, rear_pos: Vector2, rear_ang: float, front_pos: Vector2, front_ang: float,
		radius: float, lean: float, z: float, yaw: float, roll: float, delta: float) -> void:
	var bike: Node3D = b.bike
	var center := _p(pos) + Vector3(0, 0, z)
	var yb := Basis(Vector3.UP, yaw)
	var pitch := Basis(Vector3.BACK, -rot)
	var r := radius * S
	var rel_rear := _p(rear_pos) - _p(pos)
	var rel_front := _p(front_pos) - _p(pos)
	var fwd := (yb * pitch * Vector3.RIGHT).normalized()
	var lb := Basis(fwd, roll)
	var ground := center + yb * ((rel_rear + rel_front) * 0.5) - Vector3(0, r, 0)
	var lean_at := func(p: Vector3) -> Vector3: return ground + lb * (p - ground)
	bike.position = lean_at.call(center)
	bike.basis = lb * yb * pitch
	var side := (lb * yb * Vector3.BACK).normalized()
	for pair in [[b.rear, rel_rear, rear_ang], [b.front, rel_front, front_ang]]:
		var w3: Node3D = pair[0]
		w3.position = lean_at.call(center + yb * (pair[1] as Vector3))
		w3.basis = (lb * yb) * Basis.from_scale(Vector3(r / 0.32, r / 0.32, 1.0))
		(w3.get_node("Spin") as Node3D).rotation.z = -float(pair[2])
	_link(b.fork, bike.to_global(Vector3(0.37, 0.5, 0.09)), (b.front as Node3D).position + side * 0.09, side)
	_link_box(b.swing, bike.to_global(Vector3(-0.1, -0.12, 0.0)), (b.rear as Node3D).position, side)
	var torso: Node3D = b.torso
	torso.rotation.z = lerpf(torso.rotation.z, -lean * 0.45, 1.0 - exp(-10.0 * delta))
	(b.arm as Node3D).rotation.z = -torso.rotation.z * 0.6
	# Sombra de contacto: sobre el suelo, más pequeña y tenue cuanto más alto va la moto.
	var blob: Node3D = b.blob
	var gy := -track.ground_y_at(pos.x) * S
	var height := maxf(center.y - gy, 0.0)
	blob.position = Vector3(center.x, gy + 0.04, center.z)
	blob.rotation = Vector3(-PI * 0.5, yaw, 0.0)
	var k := clampf(1.0 - height / 6.0, 0.15, 1.0)
	blob.scale = Vector3(0.6 + 0.4 * k, 0.6 + 0.4 * k, 1.0)
	((blob as MeshInstance3D).material_override as StandardMaterial3D).albedo_color.a = 0.45 * k


func _set_bike_visible(b: Dictionary, on: bool) -> void:
	for k in ["bike", "rear", "front", "fork", "swing", "blob"]:
		(b[k] as Node3D).visible = on


## Rueda de motocross: neumático con tacos, llanta, radios, buje y disco de freno.
func _wheel(col: Color) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var spin := Node3D.new()
	spin.name = "Spin"
	root.add_child(spin)
	var rubber := _mat(Color(0.07, 0.07, 0.08), 0.95)
	var tire := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.235
	tm.outer_radius = 0.315
	tm.rings = 32
	tm.ring_segments = 10
	tire.mesh = tm
	tire.rotation.x = PI * 0.5
	tire.material_override = rubber
	spin.add_child(tire)
	# Tacos: bloques pequeños alrededor de la banda de rodadura.
	var knob := BoxMesh.new()
	knob.size = Vector3(0.04, 0.03, 0.05)
	var kx: Array[Transform3D] = []
	for i in 28:
		var a := TAU * i / 28.0
		var zz := 0.025 if i % 2 == 0 else -0.025
		kx.append(Transform3D(Basis(Vector3.BACK, a), Vector3(cos(a + PI * 0.5) * -0.315, sin(a + PI * 0.5) * 0.315, zz)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = knob
	mm.instance_count = kx.size()
	for i in kx.size():
		mm.set_instance_transform(i, kx[i])
	var kmi := MultiMeshInstance3D.new()
	kmi.multimesh = mm
	kmi.material_override = rubber
	spin.add_child(kmi)
	var rim := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.215
	rm.outer_radius = 0.24
	rm.rings = 28
	rm.ring_segments = 6
	rim.mesh = rm
	rim.rotation.x = PI * 0.5
	rim.material_override = _mat(Color(0.2, 0.2, 0.22).lerp(col, 0.25), 0.3, 0.8)
	spin.add_child(rim)
	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.05
	hm.bottom_radius = 0.05
	hm.height = 0.14
	hub.mesh = hm
	hub.rotation.x = PI * 0.5
	var steel := _mat(Color(0.75, 0.76, 0.8), 0.3, 0.85)
	hub.material_override = steel
	spin.add_child(hub)
	# Radios: finos, en dos planos cruzados.
	var spoke := CylinderMesh.new()
	spoke.top_radius = 0.004
	spoke.bottom_radius = 0.004
	spoke.height = 0.18
	spoke.radial_segments = 4
	for i in 18:
		var a := TAU * i / 18.0
		var s := MeshInstance3D.new()
		s.mesh = spoke
		s.material_override = steel
		s.position = Vector3(cos(a) * 0.13, sin(a) * 0.13, 0.03 if i % 2 == 0 else -0.03)
		s.rotation.z = a - PI * 0.5
		spin.add_child(s)
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.11
	dm.bottom_radius = 0.11
	dm.height = 0.008
	disc.mesh = dm
	disc.rotation.x = PI * 0.5
	disc.position.z = 0.07
	disc.material_override = steel
	spin.add_child(disc)
	return root


func _build_dust() -> void:
	_dust = GPUParticles3D.new()
	_dust.amount = 40
	_dust.lifetime = 0.8
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(-1, 1, 0)
	pm.spread = 35.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 3.0
	pm.gravity = Vector3(0, -1.5, 0)
	pm.scale_min = 0.15
	pm.scale_max = 0.5
	pm.color = _road_col.lightened(0.1)
	_dust.process_material = pm
	var q := SphereMesh.new()
	q.radius = 0.12
	q.height = 0.24
	q.radial_segments = 6
	q.rings = 3
	var dm := _mat(Color.WHITE)
	dm.vertex_color_use_as_albedo = true
	q.material = dm
	_dust.draw_pass_1 = q
	_dust.emitting = false
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust)
	# Salpicadura de barro al cruzar un charco: gotas oscuras que saltan hacia atrás y a los lados.
	_mud_fx = GPUParticles3D.new()
	_mud_fx.amount = 90
	_mud_fx.lifetime = 0.9
	var mp := ParticleProcessMaterial.new()
	mp.direction = Vector3(-0.6, 1, 0)
	mp.spread = 60.0
	mp.initial_velocity_min = 2.5
	mp.initial_velocity_max = 6.0
	mp.gravity = Vector3(0, -9.8, 0)
	mp.scale_min = 0.25
	mp.scale_max = 0.7
	mp.color = Color(0.26, 0.17, 0.1)
	_mud_fx.process_material = mp
	var drop := SphereMesh.new()
	drop.radius = 0.06
	drop.height = 0.12
	drop.radial_segments = 6
	drop.rings = 3
	var dmat := _mat(Color.WHITE, 0.2)
	dmat.vertex_color_use_as_albedo = true
	drop.material = dmat
	_mud_fx.draw_pass_1 = drop
	_mud_fx.emitting = false
	_mud_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mud_fx)


# --- Carril: moverse a lo ancho de la pista ---------------------------------

func _update_lane(delta: float) -> void:
	var crashed := moto.state != Motorcycle.State.ACTIVE
	if _was_crashed and not crashed:
		# Reaparece en el checkpoint: vuelve al centro de la pista.
		lane = 0.0
		lane_vel = 0.0
	_was_crashed = crashed
	var steer := 0.0
	if steer_enabled and not crashed and scene.race != null and scene.race.is_racing():
		steer = Input.get_action_strength(InputConfig.STEER_RIGHT) - Input.get_action_strength(InputConfig.STEER_LEFT)
	var fwd := absf(moto.chassis.linear_velocity.x) * S
	var grounded := moto.rear_wheel.grounded or moto.front_wheel.grounded
	# Como una moto real: cuanto más rápido, más rápido cambia de carril (y casi nada parada).
	var target := steer * clampf(1.2 + fwd * 0.5, 1.2, STEER_MAX)
	var k := 7.0 if grounded else 0.8    # en el aire se conserva el impulso lateral
	if crashed:
		target = 0.0
		k = 3.0
	lane_vel = lerpf(lane_vel, target, 1.0 - exp(-k * delta))
	lane += lane_vel * delta
	if absf(lane) > LANE_LIMIT:
		lane = signf(lane) * LANE_LIMIT
		lane_vel = -lane_vel * 0.3   # rebote suave contra las pacas
	var want_yaw := -atan2(lane_vel, maxf(fwd, 3.0)) if not crashed else 0.0
	var want_roll := clampf(lane_vel * 0.07 + steer * 0.12, -0.42, 0.42) if grounded and not crashed else 0.0
	_yaw = lerpf(_yaw, clampf(want_yaw, -0.45, 0.45), 1.0 - exp(-10.0 * delta))
	_roll = lerpf(_roll, want_roll, 1.0 - exp(-8.0 * delta))


## Carril de cada objeto: las monedas forman una línea en zigzag suave a lo ancho, los nitros van en
## un carril lateral y las letras cerca del centro.
func _lane_of(c: Node2D) -> float:
	if _pickup_lane.has(c):
		return _pickup_lane[c]
	var z := 0.0
	if steer_enabled:
		if c is CoinPickup:
			z = sin(c.global_position.x * 0.0009 + _lane_seed) * (ROAD_HALF - 1.6)
		elif c is NitroPickup:
			z = float(((c as NitroPickup).index * 7 + 1) % 3 - 1) * (ROAD_HALF - 2.0)
		elif c is LetterPickup:
			z = sin(c.global_position.x * 0.0006 + _lane_seed) * 1.5
	_pickup_lane[c] = z
	return z


func _lane_ok(c: Node2D) -> bool:
	if not enabled_3d or not is_instance_valid(c):
		return true
	var tol := LETTER_LANE_TOL if c is LetterPickup else PICKUP_LANE_TOL
	return absf(lane - _lane_of(c)) <= tol


# --- Cada frame: copiar la simulación 2D al mundo 3D ------------------------

func _process(delta: float) -> void:
	if not enabled_3d or moto == null or moto.chassis == null:
		return
	_time += delta
	_update_lane(delta)
	var ch := moto.chassis
	# Ruedas en su posición real (incluye la suspensión de la simulación).
	var lean := moto.intent.lean if moto.intent != null else 0.0
	_pose_bike(_me, ch.global_position, ch.global_rotation, moto.rear_wheel.global_position, moto.rear_wheel.global_rotation,
		moto.front_wheel.global_position, moto.front_wheel.global_rotation, moto.rear_wheel.radius, lean, lane, _yaw, _roll, delta)
	(_me.rider as Node3D).visible = moto.ragdoll == null
	_update_remotes(delta)
	_update_ragdoll()
	_update_pickups()
	# Polvo de la rueda trasera (más al derrapar de carril).
	var grounded := moto.rear_wheel.grounded
	_dust.emitting = grounded and (absf(moto.speed()) > 250.0 or absf(lane_vel) > 3.0)
	_dust.position = _rear3d.position + Vector3(-0.2, -0.25, 0)
	var in_mud := track.geometry.water_submerge(moto.rear_wheel.global_position, moto.rear_wheel.radius) > 0.0
	_mud_fx.emitting = in_mud and absf(moto.speed()) > 80.0
	_mud_fx.position = _rear3d.position + Vector3(-0.1, -0.2, 0)
	if in_mud:
		_dust.emitting = false
	_update_camera(delta)


func _physics_process(_delta: float) -> void:
	# Si el piloto cae, su muñeco 2D aparece después de ocultar: ocultarlo también.
	if enabled_3d and moto != null and moto.ragdoll != null and is_instance_valid(moto.ragdoll) \
			and moto.ragdoll is CanvasItem and (moto.ragdoll as CanvasItem).visible \
			and (moto.ragdoll as CanvasItem).is_visible_in_tree():
		(moto.ragdoll as CanvasItem).visible = false
		_hidden_2d.append(moto.ragdoll)
	_catch_up_pickups()


## Si la moto ya tocaba un objeto (en 2D) pero iba por otro carril, se recoge en cuanto entra en su carril.
func _catch_up_pickups() -> void:
	if not enabled_3d or not CoinPickup.lane_gate.is_valid() or moto == null or moto.chassis == null:
		return
	var mx := moto.chassis.global_position.x
	for c in _pickups.keys():
		if not is_instance_valid(c) or c.taken or not (c as Area2D).monitoring:
			continue
		if absf(c.global_position.x - mx) > 200.0:
			continue
		if (c as Area2D).overlaps_body(moto.chassis) and _lane_ok(c):
			c._on_body_entered(moto.chassis)


## Rivales en línea: cada RemoteBike (estado interpolado del servidor) se dibuja con su propio modelo 3D,
## en un carril de profundidad distinto para que no se tapen con la moto del jugador.
func _update_remotes(delta: float) -> void:
	for c in scene.get_children():
		if not (c is RemoteBike):
			continue
		var rb := c as RemoteBike
		rb.self_modulate.a = 0.0   # El fantasma 2D no se dibuja en modo 3D.
		if rb.data == null:
			continue
		if not _remotes3d.has(rb):
			_remotes3d[rb] = _make_bike(rb.data, rb.slot + 1, rb.player_name)
		var b: Dictionary = _remotes3d[rb]
		var st: Dictionary = rb._state
		var show := not st.is_empty() and rb.visible
		_set_bike_visible(b, show)
		if not show:
			continue
		var xf := Transform2D(float(st.rot), st.pos)
		var rear: Vector2 = xf * Motorcycle.rear_wheel_local(rb.stats, float(st.rear_comp))
		var front: Vector2 = xf * Motorcycle.front_wheel_local(rb.stats, float(st.front_comp))
		var lanes := [3.0, -3.0, 1.5, -1.5]
		var rlane: float = lanes[rb.slot % lanes.size()]
		_pose_bike(b, st.pos, float(st.rot), rear, float(st.rear_angle), front, float(st.front_angle),
			rb.stats.wheel_radius, float(st.lean), rlane, 0.0, 0.0, delta)
	for k in _remotes3d.keys():
		if not is_instance_valid(k):
			var b: Dictionary = _remotes3d[k]
			for n in ["bike", "rear", "front", "fork", "swing", "blob"]:
				(b[n] as Node3D).queue_free()
			_remotes3d.erase(k)


## Barra (cápsula a lo largo de su Y local) entre a y b; `side` fija hacia dónde mira de lado.
func _link(mi: MeshInstance3D, a: Vector3, b: Vector3, side: Vector3) -> void:
	var d := b - a
	var length := maxf(d.length(), 0.01)
	var y := d / length
	var x := y.cross(side).normalized()
	var z := x.cross(y)
	mi.transform = Transform3D(Basis(x, y * length, z), (a + b) * 0.5)


## Basculante (caja a lo largo de su X local) entre a y b, desplazado a un lado de la rueda.
func _link_box(mi: MeshInstance3D, a: Vector3, b: Vector3, side: Vector3) -> void:
	var d := b - a
	var length := maxf(d.length(), 0.01)
	var x := d / length
	var y := side.cross(x).normalized()
	var z := x.cross(y)
	mi.transform = Transform3D(Basis(x * length, y, z), (a + b) * 0.5 + side * 0.12)


func _update_ragdoll() -> void:
	var rd := moto.ragdoll
	if rd == null or not is_instance_valid(rd):
		if _ragdoll_root != null:
			_ragdoll_root.queue_free()
			_ragdoll_root = null
			_ragdoll_parts.clear()
		return
	if _ragdoll_root == null:
		_build_ragdoll_3d(rd)
	# Cada pieza se estira entre los extremos reales del segmento 2D (como el muñeco 2D).
	var off := Vector3(0, 0, lane)
	for e: Dictionary in _ragdoll_parts.values():
		var body: RigidBody2D = e.body
		if not is_instance_valid(body):
			continue
		var node: Node3D = e.node
		var zoff := Vector3(0, 0, float(e.z))
		if e.kind == "seg":
			var ends: Array[Vector2] = rd._segment_ends(body)
			var a := _p(ends[0]) + off + zoff
			var b := _p(ends[1]) + off + zoff
			node.transform = Transform3D(_basis_along(b - a), (a + b) * 0.5)
		elif e.kind == "end":
			var ends2: Array[Vector2] = rd._segment_ends(body)
			node.position = _p(ends2[1]) + off + zoff
			node.rotation = Vector3(0, 0, -body.global_rotation)
		else:
			node.position = _p(body.global_position) + off + zoff
			node.rotation = Vector3(0, 0, -body.global_rotation)


## Piloto caído con las MISMAS piezas que el piloto sobre la moto: casco con mentonera, visera y gafas,
## jersey, pantalón, rodilleras, guantes y botas; dos brazos y dos piernas (el 2D solo simula uno de cada).
func _build_ragdoll_3d(rd: RiderRagdoll) -> void:
	_ragdoll_root = Node3D.new()
	add_child(_ragdoll_root)
	var main := vehicle.color_primary
	var dark := vehicle.color_secondary
	var suit_m := _mat(vehicle.color_rider, 0.75)
	var pants := _mat(dark.lerp(Color(0.18, 0.18, 0.22), 0.4), 0.75)
	var boots := _mat(Color(0.85, 0.85, 0.85).lerp(dark, 0.3), 0.55)
	var gloves := _mat(Color(0.1, 0.1, 0.12), 0.7)
	var add := func(body: RigidBody2D, node: Node3D, kind: String, z: float) -> void:
		if body == null:
			node.queue_free()
			return
		_ragdoll_parts[_ragdoll_parts.size()] = {"body": body, "node": node, "kind": kind, "z": z}
	var seg := func(body: RigidBody2D, r: float, mat: Material) -> Node3D:
		var holder := Node3D.new()
		_ragdoll_root.add_child(holder)
		if body != null:
			var length := float(body.get_meta(&"len", 30.0)) * S
			var mi := MeshInstance3D.new()
			var cm := CapsuleMesh.new()
			cm.radius = r
			cm.height = length + r * 2.0
			cm.radial_segments = 12
			mi.mesh = cm
			mi.material_override = mat
			holder.add_child(mi)
		return holder
	add.call(rd.torso, seg.call(rd.torso, 0.15, suit_m), "seg", 0.0)
	for z in [-0.16, 0.16]:
		add.call(rd.arm_u, seg.call(rd.arm_u, 0.055, suit_m), "seg", z)
		add.call(rd.arm_l, seg.call(rd.arm_l, 0.048, suit_m), "seg", z)
		add.call(rd.leg_u, seg.call(rd.leg_u, 0.075, pants), "seg", z * 0.7)
		add.call(rd.leg_l, seg.call(rd.leg_l, 0.06, pants), "seg", z * 0.7)
		var glove := Node3D.new()
		_ragdoll_root.add_child(glove)
		_blob(glove, Vector3.ZERO, Vector3(0.055, 0.05, 0.05), gloves)
		add.call(rd.arm_l, glove, "end", z)
		var boot := Node3D.new()
		_ragdoll_root.add_child(boot)
		_limb(boot, Vector3(0, 0.06, 0), Vector3(0, -0.04, 0), 0.065, boots)
		_blob(boot, Vector3(0.05, -0.06, 0), Vector3(0.12, 0.05, 0.055), boots)
		add.call(rd.leg_l, boot, "end", z * 0.7)
	# Casco idéntico al del piloto en la moto.
	var head := Node3D.new()
	_ragdoll_root.add_child(head)
	var helmet_m := _mat(main.lightened(0.1), 0.2, 0.1)
	helmet_m.clearcoat_enabled = true
	var helmet := _blob(head, Vector3.ZERO, Vector3(0.15, 0.14, 0.13), helmet_m)
	_blob(helmet, Vector3(0.55, -0.45, 0), Vector3(0.45, 0.35, 0.6), helmet_m)
	_blob(helmet, Vector3(0.55, 0.65, 0), Vector3(0.75, 0.12, 0.85), _mat(dark, 0.5))
	_blob(helmet, Vector3(0.78, 0.05, 0), Vector3(0.25, 0.26, 0.75), _mat(Color(0.12, 0.14, 0.2), 0.05, 0.6))
	_blob(helmet, Vector3(0.0, 0.05, 0), Vector3(1.02, 0.2, 1.02), _mat(dark, 0.6))
	add.call(rd.head, head, "point", 0.0)


## Monedas, nitros y letras: se crean en 3D al aparecer y se ocultan al recogerlas. Flotan y giran.
func _update_pickups() -> void:
	for c in track.get_children():
		if not (c is CoinPickup or c is NitroPickup or c is LetterPickup):
			continue
		if not _pickups.has(c):
			_pickups[c] = _make_pickup(c)
		var n: Node3D = _pickups[c]
		var taken: bool = c.taken
		n.visible = not taken and c.visible
		if not n.visible:
			continue
		var bob := sin(_time * 3.0 + c.global_position.x * 0.01) * 0.12
		n.position = _p(c.global_position) + Vector3(0, bob, _lane_of(c))
		# Las letras miran a la cámara (que va detrás de la moto); monedas y nitros giran.
		n.rotation.y = _time * 2.4 if not (c is LetterPickup) else PI * 0.5 + sin(_time * 1.5) * 0.35
	for k in _pickups.keys():
		if not is_instance_valid(k):
			(_pickups[k] as Node3D).queue_free()
			_pickups.erase(k)
			_pickup_lane.erase(k)


func _make_pickup(c: Node2D) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	if c is LetterPickup:
		var tm := _mat(Color(1.0, 0.85, 0.3), 0.35, 0.3)
		tm.emission_enabled = true
		tm.emission = Color(1.0, 0.7, 0.2)
		tm.emission_energy_multiplier = 0.9
		var tile := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.6, 0.6, 0.12)
		tile.mesh = bm
		tile.material_override = tm
		root.add_child(tile)
		for side in [1.0, -1.0]:
			var lbl := Label3D.new()
			lbl.text = (c as LetterPickup).letter
			lbl.font_size = 96
			lbl.pixel_size = 0.005
			lbl.outline_size = 0
			lbl.modulate = Color(0.12, 0.1, 0.25)
			lbl.position = Vector3(0, 0, 0.065 * side)
			lbl.rotation.y = 0.0 if side > 0 else PI
			root.add_child(lbl)
	elif c is NitroPickup:
		var m := _mat(Color(0.2, 0.7, 1.0), 0.2, 0.4)
		m.emission_enabled = true
		m.emission = Color(0.2, 0.6, 1.0)
		m.emission_energy_multiplier = 1.6
		var can := _limb(root, Vector3(0, -0.22, 0), Vector3(0, 0.22, 0), 0.15, m)
		can.rotation.z = 0.3
	else:
		var m := _mat(Color(1.0, 0.78, 0.15), 0.25, 0.9)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.7, 0.1)
		m.emission_energy_multiplier = 1.0
		var coin := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.22
		cm.bottom_radius = 0.22
		cm.height = 0.05
		coin.mesh = cm
		coin.material_override = m
		coin.rotation.x = PI * 0.5
		root.add_child(coin)
	return root


# --- Cámara -----------------------------------------------------------------

func _update_camera(delta: float) -> void:
	var target := _bike.position
	var vel := moto.chassis.linear_velocity * S
	var vel3 := Vector3(vel.x, -vel.y, 0.0)
	var speed := vel3.length()
	var pos: Vector3
	var look: Vector3
	match cam_mode:
		CamMode.CHASE:
			# Tercera persona: justo detrás de la moto, un poco por encima, mirando hacia donde va.
			var fwd := Vector3(cos(_yaw * 0.6), 0.0, -sin(_yaw * 0.6))
			pos = target - fwd * (4.2 + speed * 0.04) + Vector3(0, 1.65 + speed * 0.008, 0)
			look = target + fwd * (5.0 + speed * 0.1) + Vector3(0, 0.55, 0)
			camera.fov = lerpf(camera.fov, 65.0 + clampf(speed * 0.7, 0.0, 12.0), 1.0 - exp(-3.0 * delta))
		CamMode.SIDE:
			pos = target + Vector3(2.0 + speed * 0.1, 1.4, 11.5)
			look = target + Vector3(2.0 + speed * 0.1, 0.3, 0.0)
			camera.fov = lerpf(camera.fov, 55.0, 1.0 - exp(-3.0 * delta))
		CamMode.CINEMA:
			pos = target + Vector3(-3.0 + sin(_time * 0.25) * 2.0, 1.0, 5.5 + cos(_time * 0.3) * 1.5)
			look = target + Vector3(1.5, 0.3, 0.0)
			camera.fov = lerpf(camera.fov, 50.0, 1.0 - exp(-3.0 * delta))
	# Sin meterse bajo el suelo.
	var gy := _terrain_y(pos.x / S, pos.z)
	pos.y = maxf(pos.y, gy + 1.0)
	if not _cam_ready:
		_cam_pos = pos
		_cam_look = look
		_cam_ready = true
	var k := 1.0 - exp(-7.0 * delta)
	_cam_pos = _cam_pos.lerp(pos, k)
	# El lado (z) sigue más rápido: la moto queda siempre centrada al cambiar de carril.
	_cam_pos.z = lerpf(_cam_pos.z, pos.z, 1.0 - exp(-12.0 * delta))
	_cam_look = _cam_look.lerp(look, 1.0 - exp(-10.0 * delta))
	camera.global_position = _cam_pos
	camera.look_at(_cam_look, Vector3.UP)
	if cam_mode == CamMode.CHASE:
		camera.rotate_object_local(Vector3.FORWARD, -_roll * 0.2)   # leve balanceo al inclinarse


# --- Cambiar entre 2D y 3D --------------------------------------------------

func set_3d(on: bool) -> void:
	enabled_3d = on
	visible = on
	camera.current = on
	if scene.touch != null:
		scene.touch.show_lanes = on and steer_enabled
	if on:
		_hide_2d()
	else:
		_show_2d()
	SaveManager.data.settings["view_3d"] = on
	if not on:
		for c in scene.get_children():
			if c is RemoteBike:
				(c as RemoteBike).self_modulate.a = 1.0


func _hide_2d() -> void:
	_show_2d()
	for n in [scene.track, scene.moto, scene.foreground, scene.get_node_or_null("Effects"), scene.get_node_or_null("NightDarkness")]:
		if n is CanvasItem and n.visible:
			n.visible = false
			_hidden_2d.append(n)
		elif n is CanvasLayer and n.visible:
			n.visible = false
			_hidden_layers.append(n)
	if scene.backdrop != null and scene.backdrop.visible:
		scene.backdrop.visible = false
		_hidden_layers.append(scene.backdrop)
	# El muñeco del piloto al caer vive fuera de la moto: también se oculta.
	if moto.ragdoll != null and is_instance_valid(moto.ragdoll) and moto.ragdoll is CanvasItem:
		(moto.ragdoll as CanvasItem).visible = false
		_hidden_2d.append(moto.ragdoll)
	_cam_ready = false


func _show_2d() -> void:
	for n in _hidden_2d:
		if is_instance_valid(n):
			n.visible = true
	for n in _hidden_layers:
		if is_instance_valid(n):
			n.visible = true
	_hidden_2d.clear()
	_hidden_layers.clear()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_V:
			set_3d(not enabled_3d)
			get_viewport().set_input_as_handled()
		elif k == KEY_C and enabled_3d:
			cam_mode = ((int(cam_mode) + 1) % 3) as CamMode
			_cam_ready = false
			get_viewport().set_input_as_handled()


## Pieza de carrocería: perfil lateral (x adelante, y arriba) extruido `width` en z, con las
## aristas biseladas para que capte la luz como un plástico moldeado.
func _shell(parent: Node3D, profile: Array, width: float, mat: Material, bevel: float = 0.025) -> MeshInstance3D:
	var outer := PackedVector2Array(profile)
	var center := Vector2.ZERO
	for p in outer:
		center += p
	center /= outer.size()
	var inner := PackedVector2Array()
	for p in outer:
		var d := p - center
		inner.append(p - d.normalized() * minf(bevel, d.length() * 0.4))
	var tris := Geometry2D.triangulate_polygon(inner)
	var hw := width * 0.5
	var hb := hw - bevel
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := outer.size()
	for side in [1.0, -1.0]:
		var face_n := Vector3(0, 0, side)
		for t in range(0, tris.size(), 3):
			var a := inner[tris[t]]
			var b := inner[tris[t + 1]]
			var cc := inner[tris[t + 2]]
			_tri(st, Vector3(a.x, a.y, side * hw), Vector3(b.x, b.y, side * hw), Vector3(cc.x, cc.y, side * hw), face_n)
		for i in n:
			var j := (i + 1) % n
			var mid := (outer[i] + outer[j]) * 0.5 - center
			var out := Vector3(mid.x, mid.y, 0).normalized() + face_n
			var a := Vector3(outer[i].x, outer[i].y, side * hb)
			var b := Vector3(outer[j].x, outer[j].y, side * hb)
			var cc := Vector3(inner[j].x, inner[j].y, side * hw)
			var d := Vector3(inner[i].x, inner[i].y, side * hw)
			_tri(st, a, b, cc, out)
			_tri(st, a, cc, d, out)
	for i in n:
		var j := (i + 1) % n
		var mid := (outer[i] + outer[j]) * 0.5 - center
		var out := Vector3(mid.x, mid.y, 0)
		var a := Vector3(outer[i].x, outer[i].y, hb)
		var b := Vector3(outer[j].x, outer[j].y, hb)
		var cc := Vector3(outer[j].x, outer[j].y, -hb)
		var d := Vector3(outer[i].x, outer[i].y, -hb)
		_tri(st, a, b, cc, out)
		_tri(st, a, cc, d, out)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## Triángulo con la cara frontal hacia `outward` (en Godot el frente es el sentido horario).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	if (c - a).cross(b - a).dot(outward) < 0.0:
		var tmp := b
		b = c
		c = tmp
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func _tri_col(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, col: Color) -> void:
	st.set_color(col)
	_tri(st, a, b, c, outward)