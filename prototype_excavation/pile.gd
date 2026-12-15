class_name Pile
extends MeshInstance3D
## The visible contents of a container: one cheap lumpy mound, speckled in the proportions of what is really in there.

const RINGS := 4
const SIDES := 12

var radius := 0.2
var height := 0.1
var _key := ""

func _init(r: float, h: float) -> void:
	radius = r
	height = h
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false

## Rebuilt only when the mixture has changed by a twentieth or so.
func show_mix(store: MaterialStore) -> void:
	var total := store.total()
	visible = total > 0.001
	if not visible:
		return
	var key := ""
	for m in store.amounts.size():
		key += str(ceili(store.amounts[m] / total * 20.0 - 0.01)) + ","
	if key == _key:
		return
	_key = key
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var pts: Array = []
	for j in RINGS + 1:
		var t := float(j) / RINGS
		var ring: Array = []
		for i in SIDES:
			var a := TAU * (i + 0.5 * (j % 2)) / SIDES
			var lump := 1.0 + rng.randf_range(-0.12, 0.12)
			ring.append(Vector3(cos(a) * radius * t, height * (1.0 - t * t) * lump + rng.randf_range(-0.012, 0.012), sin(a) * radius * t))
		pts.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in RINGS:
		for i in SIDES:
			var k := (i + 1) % SIDES
			_tri(st, rng, store, total, pts[j][i], pts[j + 1][i], pts[j + 1][k])
			_tri(st, rng, store, total, pts[j][i], pts[j + 1][k], pts[j][k])
	st.generate_normals()
	mesh = st.commit()

func _tri(st: SurfaceTool, rng: RandomNumberGenerator, store: MaterialStore, total: float, a: Vector3, b: Vector3, c: Vector3) -> void:
	var pick := rng.randf() * total
	var mat := 0
	var run := 0.0
	for m in store.amounts.size():
		if store.amounts[m] <= 0.0:
			continue
		mat = m
		run += store.amounts[m]
		if pick <= run:
			break
	var col: Color = Economy.MATERIAL_COLORS[mat] * rng.randf_range(0.85, 1.15)
	col.a = 1.0
	st.set_smooth_group(-1)
	for v in [a, b, c]:
		st.set_color(col)
		st.add_vertex(v)
