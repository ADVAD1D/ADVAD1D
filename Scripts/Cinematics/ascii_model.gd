extends RefCounted
## A sprite turned into a small 3D model and drawn as ASCII, for the feed illustrations
## (ascii_feed.gd's model). The sprite's shape (its alpha) is extruded into a solid: thicker
## away from its edges, with a ridge down its middle column (the fuselage), and walls round
## its outline. render(angle) spins it around its vertical axis and draws it, seen from above
## at elevation_degrees with an orthographic camera, into a grid of glyph cells: each cell
## shows the nearest point that falls in it, lit by a fixed light, as a glyph of the ramp (dark
## to bright). The sprite's grey bands (ship_color.gdshader) shade it too: outline darker,
## details brighter.

## Height of the model's underside (the walls go down to it).
const BOTTOM: float = -0.6
## Wall points are this far apart, in texels.
const WALL_STEP: float = 0.5
## Model units of thickness: base, and how much more away from the edges and on the ridge.
const BASE_HEIGHT: float = 0.4
const EDGE_HEIGHT: float = 1.2
const RIDGE_HEIGHT: float = 2.4
## Width (texels) of the ridge's bell, and texels from the edge it takes to rise.
const RIDGE_WIDTH: float = 2.6
const EDGE_RAMP: float = 3.0
## Light direction in view space (x right, y up, z toward the camera).
const LIGHT := Vector3(-0.75, 0.5, 0.45)
## Part of the grid the model fills at most.
const FILL: float = 0.94
## Most picture pixels between two points: a texel drawn bigger is sampled several times, so
## no cell between its points is left empty.
const POINT_SPACING: float = 2.0
## Floats per point: position (x, y, z), normal (x, y, z), albedo.
const STRIDE: int = 7

var _cells: Vector2i
var _cell_size: Vector2i
var _ramp: String
var _points: PackedFloat32Array = PackedFloat32Array()
## Picture pixels per texel of the sprite.
var _scale: float = 1.0
var _cos_elevation: float
var _sin_elevation: float
var _light: Vector3 = LIGHT.normalized()

var _width: int
var _height: int
var _inside: PackedByteArray = PackedByteArray()
var _distance: PackedInt32Array = PackedInt32Array()
var _centre: Vector2


func _init(source: Image, cells: Vector2i, cell_size: Vector2i, elevation_degrees: float,
		ramp: String) -> void:
	_cells = cells
	_cell_size = cell_size
	_ramp = ramp if not ramp.is_empty() else "#"
	_cos_elevation = cos(deg_to_rad(elevation_degrees))
	_sin_elevation = sin(deg_to_rad(elevation_degrees))
	var image: Image = source.duplicate() as Image
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	_build(image)


## The model's rows of glyphs (cells.x characters each, spaces where it isn't) at the angle
## (radians) around its vertical axis.
func render(angle: float) -> PackedStringArray:
	var count: int = _cells.x * _cells.y
	var depths: PackedFloat32Array = PackedFloat32Array()
	depths.resize(count)
	depths.fill(-1.0e9)
	var shades: PackedFloat32Array = PackedFloat32Array()
	shades.resize(count)
	shades.fill(-1.0)
	var c: float = cos(angle)
	var s: float = sin(angle)
	var to_column: float = _scale / _cell_size.x
	var to_row: float = _scale / _cell_size.y
	var half: Vector2 = Vector2(_cells) * 0.5
	for i in range(0, _points.size(), STRIDE):
		var nx: float = _points[i + 3] * c - _points[i + 5] * s
		var ny: float = _points[i + 4]
		var nz: float = _points[i + 3] * s + _points[i + 5] * c
		var toward: float = ny * _sin_elevation + nz * _cos_elevation
		if toward < -0.05:
			continue
		var x: float = _points[i] * c - _points[i + 2] * s
		var y: float = _points[i + 1]
		var z: float = _points[i] * s + _points[i + 2] * c
		var column: int = floori(half.x + x * to_column)
		var row: int = floori(half.y + (z * _sin_elevation - y * _cos_elevation) * to_row)
		if column < 0 or row < 0 or column >= _cells.x or row >= _cells.y:
			continue
		var cell: int = row * _cells.x + column
		var depth: float = y * _sin_elevation + z * _cos_elevation
		if depth <= depths[cell]:
			continue
		depths[cell] = depth
		var up: float = ny * _cos_elevation - nz * _sin_elevation
		var light: float = nx * _light.x + up * _light.y + toward * _light.z
		shades[cell] = clampf((light - 0.05) / 0.85, 0.0, 1.0) * _points[i + 6]
	var rows: PackedStringArray = PackedStringArray()
	var last: int = _ramp.length() - 1
	for row in _cells.y:
		var line: String = ""
		for column in _cells.x:
			var shade: float = shades[row * _cells.x + column]
			line += " " if shade < 0.0 else _ramp[mini(roundi(shade * last), last)]
		rows.append(line)
	return rows


func _build(image: Image) -> void:
	_width = image.get_width()
	_height = image.get_height()
	_inside.resize(_width * _height)
	var albedo: PackedFloat32Array = PackedFloat32Array()
	albedo.resize(_width * _height)
	var bounds_min: Vector2i = Vector2i(_width, _height)
	var bounds_max: Vector2i = Vector2i(-1, -1)
	for y in _height:
		for x in _width:
			var colour: Color = image.get_pixel(x, y)
			if colour.a <= 0.5:
				continue
			_inside[y * _width + x] = 1
			var grey: float = colour.get_luminance()
			albedo[y * _width + x] = 0.6 if grey < 0.1 else (0.85 if grey < 0.6 else 1.0)
			bounds_min = Vector2i(mini(bounds_min.x, x), mini(bounds_min.y, y))
			bounds_max = Vector2i(maxi(bounds_max.x, x), maxi(bounds_max.y, y))
	if bounds_max.x < 0:
		return
	_centre = Vector2(bounds_min + bounds_max + Vector2i.ONE) * 0.5
	_measure_distance()
	# as big as fits the grid at any angle (a turn sweeps a circle of that radius)
	var radius: float = 0.0
	var top: float = -BOTTOM
	for y in _height:
		for x in _width:
			if _inside[y * _width + x] == 1:
				radius = maxf(radius, Vector2(absf(x + 0.5 - _centre.x) + 0.5,
						absf(y + 0.5 - _centre.y) + 0.5).length())
				top = maxf(top, _height_at(x, y))
	var grid_px: Vector2 = Vector2(_cells * _cell_size) * FILL * 0.5
	_scale = minf(grid_px.x / maxf(radius, 0.001),
			grid_px.y / maxf(radius * _sin_elevation + top * _cos_elevation, 0.001))
	var samples: int = maxi(1, ceili(_scale / POINT_SPACING))
	for y in _height:
		for x in _width:
			if _inside[y * _width + x] == 1:
				_add_texel(x, y, albedo[y * _width + x], samples)
	_inside = PackedByteArray()
	_distance = PackedInt32Array()


## The texel's top (samples x samples points) and its walls where the shape ends.
func _add_texel(x: int, y: int, albedo: float, samples: int) -> void:
	var h: float = _height_at(x, y)
	var normal: Vector3 = Vector3(-(_height_at(x + 1, y) - _height_at(x - 1, y)) * 0.5, 1.0,
			-(_height_at(x, y + 1) - _height_at(x, y - 1)) * 0.5).normalized()
	var left: float = x - _centre.x
	var front: float = y - _centre.y
	for i in samples:
		for j in samples:
			_add_point(Vector3(left + (i + 0.5) / samples, h, front + (j + 0.5) / samples), normal,
					albedo)
	for side in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		if _is_inside(x + side.x, y + side.y):
			continue
		var wall_normal: Vector3 = Vector3(side.x, 0.0, side.y)
		for i in samples:
			# along the texel's side, on its edge
			var along: float = (i + 0.5) / samples
			var wall_x: float = left + (0.5 + side.x * 0.5 if side.x != 0 else along)
			var wall_z: float = front + (0.5 + side.y * 0.5 if side.y != 0 else along)
			var wall: float = BOTTOM
			while wall < h:
				_add_point(Vector3(wall_x, wall, wall_z), wall_normal, albedo)
				wall += WALL_STEP / samples


func _add_point(position: Vector3, normal: Vector3, albedo: float) -> void:
	_points.append_array([position.x, position.y, position.z, normal.x, normal.y, normal.z,
			albedo])


func _is_inside(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < _width and y < _height and _inside[y * _width + x] == 1


## Thickness at a texel: rises over the first EDGE_RAMP texels from the edge, plus the ridge.
func _height_at(x: int, y: int) -> float:
	if not _is_inside(x, y):
		return BOTTOM
	var d: float = _distance[y * _width + x]
	var edge: float = minf(1.0, (d - 1.0) / EDGE_RAMP)
	var bell: float = exp(-pow((x + 0.5 - _centre.x) / RIDGE_WIDTH, 2.0))
	return BASE_HEIGHT + EDGE_HEIGHT * edge + RIDGE_HEIGHT * bell * minf(1.0, (d - 1.0) / 2.0)


## Chessboard distance from every texel of the shape to the nearest one outside (1 on the
## edge), in two passes.
func _measure_distance() -> void:
	_distance.resize(_width * _height)
	for i in _inside.size():
		_distance[i] = 1 << 20 if _inside[i] == 1 else 0
	for y in _height:
		for x in _width:
			if _distance[y * _width + x] > 0:
				var best: int = _distance[y * _width + x]
				for offset in [Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]:
					best = mini(best, _distance_at(x + offset.x, y + offset.y) + 1)
				_distance[y * _width + x] = best
	for y in range(_height - 1, -1, -1):
		for x in range(_width - 1, -1, -1):
			if _distance[y * _width + x] > 0:
				var best: int = _distance[y * _width + x]
				for offset in [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1)]:
					best = mini(best, _distance_at(x + offset.x, y + offset.y) + 1)
				_distance[y * _width + x] = best


func _distance_at(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= _width or y >= _height:
		return 0
	return _distance[y * _width + x]
