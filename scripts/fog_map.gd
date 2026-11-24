extends RefCounted
class_name FogMap
## What the player has seen: a coarse grid over the whole world (8 m cells). The minimap darkens whatever is still 0.

const SIZE := 150
const WORLD := 1200.0

var data: PackedByteArray = PackedByteArray()
var img: Image
var tex: ImageTexture
var dirty: bool = false

func _init() -> void:
	data.resize(SIZE * SIZE)
	data.fill(0)
	img = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_R8, data)
	tex = ImageTexture.create_from_image(img)

func _cell(v: float) -> int:
	return int(floor((v + WORLD * 0.5) / (WORLD / SIZE)))

## Marks the ground within `radius` metres of (x, z) as seen, with a soft edge.
func reveal(x: float, z: float, radius: float) -> void:
	var cs := WORLD / SIZE
	var cx := _cell(x)
	var cz := _cell(z)
	var rc := int(ceil(radius / cs)) + 1
	for dz in range(-rc, rc + 1):
		for dx in range(-rc, rc + 1):
			var gx := cx + dx
			var gz := cz + dz
			if gx < 0 or gz < 0 or gx >= SIZE or gz >= SIZE:
				continue
			var d := Vector2(dx * cs, dz * cs).length()
			var v := int(clampf((radius - d) / (cs * 1.5), 0.0, 1.0) * 255.0)
			var i := gz * SIZE + gx
			if v > data[i]:
				data[i] = v
				dirty = true

func explored_at(x: float, z: float) -> bool:
	var gx := _cell(x)
	var gz := _cell(z)
	if gx < 0 or gz < 0 or gx >= SIZE or gz >= SIZE:
		return false
	return data[gz * SIZE + gx] > 100

## Pushes new cells to the texture the map shader reads.
func flush() -> void:
	if not dirty:
		return
	dirty = false
	img = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_R8, data)
	tex.update(img)

func explored_cells() -> int:
	var n := 0
	for b in data:
		if b > 100:
			n += 1
	return n

func to_base64() -> String:
	return Marshalls.raw_to_base64(data)

func from_base64(s: String) -> void:
	var raw := Marshalls.base64_to_raw(s)
	if raw.size() == SIZE * SIZE:
		data = raw
		dirty = true
		flush()
