extends Node3D

enum TrackType { CIRCLE, ELLIPSE, TREFOIL, S_SHAPE }
@export var track_type: TrackType = TrackType.CIRCLE

@export var radius: float = 40.0
@export var track_width: float = 12.0
@export var segments: int = 100 # 增加分段数以获得更平滑的曲线
@export var wall_height: float = 2.0

# 椭圆参数
@export var ellipse_ratio: float = 0.6 # 短轴/长轴

# S形/三叶草参数
@export var wave_amplitude: float = 15.0
@export var wave_freq: float = 3.0

func _ready():
	generate_track()

func generate_track():
	# 清除现有的墙和检查点
	for child in get_children():
		if child.is_in_group("wall") or child.is_in_group("checkpoint"):
			child.queue_free()
			
	var points = _generate_path_points()
	_create_track_from_points(points)

func _generate_path_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	var angle_step = TAU / segments
	
	for i in range(segments + 1): # +1 to close the loop
		var t = i * angle_step
		# 如果是闭环，最后一个点应该等于第一个点
		if i == segments:
			t = 0.0
			
		var x = 0.0
		var z = 0.0
		
		match track_type:
			TrackType.CIRCLE:
				x = cos(t) * radius
				z = sin(t) * radius
				
			TrackType.ELLIPSE:
				x = cos(t) * radius
				z = sin(t) * radius * ellipse_ratio
				
			TrackType.TREFOIL:
				# r = R + A * sin(k * t)
				var r = radius + wave_amplitude * sin(wave_freq * t)
				x = cos(t) * r
				z = sin(t) * r
				
			TrackType.S_SHAPE:
				# 这是一个简单的“花生”形状或弯曲形状
				# x = R * cos(t)
				# z = R * sin(t) * (1 + 0.5 * sin(2*t))
				# 或者只是一个压扁的扭曲圆
				x = cos(t) * radius
				z = sin(t) * radius * (0.8 + 0.4 * sin(2.0 * t))
		
		points.append(Vector3(x, 0, z))
		
	return points

func _create_track_from_points(points: Array[Vector3]):
	for i in range(points.size() - 1):
		var p1 = points[i]
		var p2 = points[i+1]
		
		# 计算方向向量 (Tangent)
		var tangent = (p2 - p1).normalized()
		
		# 计算法线向量 (Normal, perpendicular to tangent)
		# 假设 Y 是上，Normal 是 Tangent 绕 Y 旋转 90 度
		var normal = tangent.cross(Vector3.UP).normalized()
		
		# 计算墙的位置
		var inner_pos = p1 + normal * (track_width / 2.0)
		var outer_pos = p1 - normal * (track_width / 2.0)
		
		# 计算这一段的长度
		var segment_len = p1.distance_to(p2)
		
		# 生成墙
		_create_wall_segment(inner_pos, tangent, segment_len, "InnerWall")
		_create_wall_segment(outer_pos, tangent, segment_len, "OuterWall")
		
		# 生成检查点 (Checkpoint)
		# 每隔一定距离或每个点都生成？为了精度，每个点生成一个，但碰撞体薄一点
		_create_checkpoint(p1, normal, i)

func _create_wall_segment(pos: Vector3, forward: Vector3, length: float, group_name: String):
	var wall = StaticBody3D.new()
	wall.add_to_group("wall")
	add_child(wall)
	
	# 位置：需要稍微抬高
	wall.position = Vector3(pos.x, wall_height / 2.0, pos.z)
	
	# 旋转：朝向 forward
	# look_at 会让 -Z 指向目标。如果 forward 是 +Z 方向...
	# 简单的做法是构造 Basis
	if forward.length_squared() > 0.001:
		wall.look_at(wall.position + forward, Vector3.UP)
	
	# 碰撞体
	var shape = CollisionShape3D.new()
	var box = BoxShape3D.new()
	# 稍微加长覆盖缝隙
	box.size = Vector3(0.5, wall_height, length + 0.5) 
	shape.shape = box
	wall.add_child(shape)
	
	# Mesh
	var mesh_inst = MeshInstance3D.new()
	var box_mesh = BoxMesh.new()
	box_mesh.size = box.size
	
	var mat = StandardMaterial3D.new()
	if group_name == "InnerWall":
		mat.albedo_color = Color(0.8, 0.2, 0.2)
	else:
		mat.albedo_color = Color(0.2, 0.2, 0.8)
	box_mesh.material = mat
	
	mesh_inst.mesh = box_mesh
	wall.add_child(mesh_inst)

func _create_checkpoint(center: Vector3, normal: Vector3, index: int):
	var area = Area3D.new()
	area.add_to_group("checkpoint")
	area.set_meta("index", index)
	# Checkpoint 放在 Layer 3 (4), Car 检测 Mask 3
	area.collision_layer = 4 
	area.collision_mask = 0 # 不检测别人
	
	add_child(area)
	
	area.position = Vector3(center.x, 1.0, center.z)
	
	# 旋转使其横跨跑道
	# normal 是横向向量
	if normal.length_squared() > 0.001:
		area.look_at(area.position + normal, Vector3.UP)
		
	var shape = CollisionShape3D.new()
	var box = BoxShape3D.new()
	# 宽度覆盖跑道，厚度很薄
	box.size = Vector3(0.5, 2.0, track_width + 2.0) # X是朝向normal的深度?
	# wait, look_at(pos + normal) means -Z aligns with normal.
	# Box size is (x, y, z).
	# So Z axis should be the wide one? No.
	# If local -Z is normal (width direction), then Z size should be track_width.
	# But look_at aligns -Z.
	# Actually, let's just use Basis.
	# If we look along 'normal', the local Z axis is along the width.
	# So size.z should be track_width.
	# size.x (thickness) should be small.
	
	box.size = Vector3(0.5, 2.0, track_width + 4.0) # 稍微宽一点
	shape.shape = box
	area.add_child(shape)
	
	# Debug visualization (optional, invisible in game usually)
	# var mesh = MeshInstance3D.new()
	# var bm = BoxMesh.new()
	# bm.size = box.size
	# var mat = StandardMaterial3D.new()
	# mat.albedo_color = Color(0, 1, 0, 0.2)
	# mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# bm.material = mat
	# mesh.mesh = bm
	# area.add_child(mesh)
