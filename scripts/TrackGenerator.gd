extends Node3D

@export var radius: float = 40.0
@export var track_width: float = 12.0
@export var segments: int = 60
@export var wall_height: float = 2.0

func _ready():
	# 清除现有的手动放置的墙（如果有）
	for child in get_children():
		if child.is_in_group("wall"):
			child.queue_free()
			
	_generate_circular_track()

func _generate_circular_track():
	var angle_step = TAU / segments
	var inner_radius = radius - track_width / 2.0
	var outer_radius = radius + track_width / 2.0
	
	# 生成内圈和外圈
	_create_wall_ring(inner_radius, angle_step, "InnerWall")
	_create_wall_ring(outer_radius, angle_step, "OuterWall")

func _create_wall_ring(ring_radius: float, angle_step: float, prefix: String):
	# 计算每一段墙的长度
	# 弦长公式：2 * r * sin(theta/2)
	var segment_length = 2.0 * ring_radius * sin(angle_step / 2.0)
	# 稍微加长一点以避免缝隙
	segment_length += 0.2
	
	for i in range(segments):
		var angle = i * angle_step
		var next_angle = (i + 1) * angle_step
		
		# 当前段的中心角度
		var mid_angle = angle + angle_step / 2.0
		
		var pos_x = cos(mid_angle) * ring_radius
		var pos_z = sin(mid_angle) * ring_radius
		
		var wall = StaticBody3D.new()
		wall.name = "%s_%d" % [prefix, i]
		wall.add_to_group("wall")
		add_child(wall)
		
		# 设置位置
		wall.position = Vector3(pos_x, wall_height / 2.0, pos_z)
		
		# 设置旋转：朝向切线方向
		# 在 (x, z) 处的切线角度是 mid_angle + 90度 (PI/2)
		wall.rotation.y = -mid_angle # Godot 的旋转方向可能需要调整，试错法
		
		# 创建碰撞形状
		var shape = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = Vector3(0.5, wall_height, segment_length) # 墙厚度 0.5
		shape.shape = box
		wall.add_child(shape)
		
		# 创建 Mesh
		var mesh_instance = MeshInstance3D.new()
		var box_mesh = BoxMesh.new()
		box_mesh.size = box.size
		
		# 材质
		var material = StandardMaterial3D.new()
		if prefix == "InnerWall":
			material.albedo_color = Color(0.8, 0.2, 0.2) # 红色内墙
		else:
			material.albedo_color = Color(0.2, 0.2, 0.8) # 蓝色外墙
			
		box_mesh.material = material
		mesh_instance.mesh = box_mesh
		wall.add_child(mesh_instance)
