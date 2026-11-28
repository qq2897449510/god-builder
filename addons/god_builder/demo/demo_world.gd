extends Node3D
## 插件 demo 的最小世界接口：平地 + 禁建区表。
## 宿主游戏只要实现 height_at() 和可选的 add/remove/is_build_zone()，
## 就能把 GodBuilder 接进去（不需要本文件）。

var _zones: Array = []   # Vector3(x, z, radius)


func height_at(_x: float, _z: float) -> float:
	return 0.0


func _biome_of(_x: float, _z: float) -> int:
	return 9


func add_build_zone(x: float, z: float, radius: float) -> void:
	_zones.append(Vector3(x, z, radius))


func remove_build_zone(x: float, z: float, radius: float) -> void:
	for i in range(_zones.size() - 1, -1, -1):
		var zn: Vector3 = _zones[i]
		if absf(zn.x - x) < 0.05 and absf(zn.y - z) < 0.05 and absf(zn.z - radius) < 0.05:
			_zones.remove_at(i)
			return


func is_build_zone(x: float, z: float) -> bool:
	for zn in _zones:
		if Vector2(zn.x - x, zn.y - z).length() <= zn.z:
			return true
	return false
