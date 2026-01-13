extends VehicleBody3D

class_name Car

# 神经网络实例
var network: NeuralNetwork
# 生存状态
var is_alive: bool = true
# 适应度（分数）
var fitness: float = 0.0
# 存活时间
var time_alive: float = 0.0
# 初始位置
var start_position: Vector3
# 最大不移动时间（防止原地打转刷分）
var idle_time: float = 0.0

# 记录总行驶里程
var total_distance: float = 0.0
# 记录平均速度
var avg_speed: float = 0.0
var speed_samples: int = 0
# 记录平均偏离中心程度
var avg_center_deviation: float = 0.0

# 实时数据供可视化使用
var current_inputs: Array = []
var current_outputs: Array = []

# 传感器节点路径
@onready var sensors = $Sensors
@onready var checkpoint_detector = $CheckpointDetector

# 检查点逻辑
var next_checkpoint_id: int = 0
var laps_completed: int = 0
var checkpoint_score: float = 0.0

func _ready():
	start_position = global_position
	# 启用接触监视，以便检测碰撞
	contact_monitor = true
	max_contacts_reported = 1
	
	# 连接检查点信号
	if checkpoint_detector:
		checkpoint_detector.area_entered.connect(_on_checkpoint_entered)

func _on_checkpoint_entered(area: Area3D):
	if not is_alive: return
	
	if area.is_in_group("checkpoint"):
		var idx = area.get_meta("index")
		
		# 正常通过下一个检查点
		if idx == next_checkpoint_id:
			next_checkpoint_id += 1
			checkpoint_score += 10.0
			# 奖励时间
			idle_time = 0.0
			
		# 完成一圈 (从最后一个回到0)
		# 假设我们不知道最大检查点数，但如果 idx 是 0 且我们已经跑了很多个，就算一圈
		elif idx == 0 and next_checkpoint_id > 10:
			laps_completed += 1
			next_checkpoint_id = 1
			checkpoint_score += 50.0 # 圈数奖励
			
		# 稍微宽容一点：如果跳过了一个检查点 (比如 0 -> 2)，可能算作弊或者漏检
		# 这里为了简单，只允许按顺序通过


func _physics_process(delta):
	if not is_alive:
		engine_force = 0
		brake = 10.0
		return

	time_alive += delta
	
	# 如果速度太慢，增加 idle 时间
	if linear_velocity.length() < 0.5:
		idle_time += delta
	else:
		idle_time = 0.0
		
	# 如果长时间不动，判定死亡
	if idle_time > 3.0:
		die()
		
	# 简单的翻车检测
	if transform.basis.y.dot(Vector3.UP) < 0.5:
		die()

	# 收集传感器输入
	current_inputs = _get_sensor_data()
	
	# 神经网络决策
	if network:
		current_outputs = network.feed_forward(current_inputs)
		_apply_control(current_outputs)
		
	# 更新统计数据
	var current_speed = linear_velocity.length()
	total_distance += current_speed * delta
	
	avg_speed = ((avg_speed * speed_samples) + current_speed) / (speed_samples + 1)
	speed_samples += 1
	
	# 计算偏离中心程度 (S1 和 S5 的差值)
	if current_inputs.size() >= 5:
		# S1 (Left) is index 0, S5 (Right) is index 4
		var left_dist = current_inputs[0]
		var right_dist = current_inputs[4]
		var deviation = abs(left_dist - right_dist)
		avg_center_deviation = ((avg_center_deviation * (speed_samples-1)) + deviation) / speed_samples
		
	# 更新适应度
	# 核心奖励：检查点分数 + 行驶距离
	# 辅助奖励：平均速度
	# 惩罚：偏离中心
	fitness = checkpoint_score * 5.0 + total_distance * 0.5 + avg_speed * 1.0 - avg_center_deviation * 5.0
	
	# 如果倒车，大幅扣分
	if current_speed > 0.1 and transform.basis.z.dot(linear_velocity.normalized()) < 0:
		fitness -= 1.0 * delta

# 获取传感器数据
func _get_sensor_data() -> Array:
	var data = []
	# 遍历 Sensors 节点下的所有 RayCast3D
	if sensors:
		for ray in sensors.get_children():
			if ray is RayCast3D:
				var dist_val = 0.0
				if ray.is_colliding():
					var collision_point = ray.get_collision_point()
					var origin = ray.global_position
					var max_dist = abs(ray.target_position.z) # 假设射线主要向 Z 轴投射
					if max_dist < 0.1: max_dist = abs(ray.target_position.x) # 或者是 X
					if max_dist < 0.1: max_dist = 10.0 # 默认值
					
					var current_dist = origin.distance_to(collision_point)
					# 归一化：1.0 表示贴得很近，0.0 表示没检测到或很远
					dist_val = 1.0 - clamp(current_dist / max_dist, 0.0, 1.0)
				data.append(dist_val)
	
	# 添加当前速度作为输入
	data.append(clamp(linear_velocity.length() / 20.0, 0.0, 1.0))
	return data

# 应用控制信号
func _apply_control(outputs: Array):
	# Output 0: Steering (-1 left, 1 right)
	var steer_input = outputs[0]
	steering = steer_input * 0.4 # 最大转向角度限制
	
	# Output 1: Acceleration/Brake (-1 brake, 1 accel)
	var accel_input = outputs[1]
	if accel_input > 0:
		engine_force = accel_input * 300.0 # 引擎动力
		brake = 0.0
	else:
		engine_force = 0.0
		brake = -accel_input * 5.0 # 刹车力度

# 碰撞回调（需要在场景中连接 body_entered 信号）
func _on_body_entered(body):
	if not is_alive: return
	# 忽略地面碰撞
	if body.is_in_group("ground"):
		return
		
	# 撞到墙壁或其他障碍物
	if body.is_in_group("wall"):
		die()

func die():
	is_alive = false
	engine_force = 0
	brake = 10.0
