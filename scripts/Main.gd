extends Node3D

const POPULATION_SIZE = 50
const MUTATION_RATE = 0.1
const TIMEOUT = 20.0 # 单车最大时间
const DEFAULT_LAYER_CONFIG: Array[int] = [6, 8, 8, 2] # 默认网络结构：输入6，隐藏8,8，输出2

# 预加载场景
const CarScene = preload("res://scenes/Car.tscn")
const TrackScene = preload("res://scenes/Track.tscn")

var networks: Array[NeuralNetwork] = []
var fitness_results: Array[float] = []

var generation: int = 1
var current_car_index: int = 0
var current_car: Car = null
var current_car_time: float = 0.0

# 适应度计算辅助
var last_angle: float = 0.0
var total_angle: float = 0.0

@onready var label_info = $CanvasLayer/Label
@onready var camera = $Camera3D

# 可视化 UI 引用
@onready var network_viz = $CanvasLayer/NetworkPanel/NetworkVisualizer
@onready var label_speed = $CanvasLayer/SensorPanel/VBoxContainer/LabelSpeed
@onready var speed_bar = $CanvasLayer/SensorPanel/VBoxContainer/SpeedBar
@onready var sensor_bars = [
	$CanvasLayer/SensorPanel/VBoxContainer/Sensor1,
	$CanvasLayer/SensorPanel/VBoxContainer/Sensor2,
	$CanvasLayer/SensorPanel/VBoxContainer/Sensor3,
	$CanvasLayer/SensorPanel/VBoxContainer/Sensor4,
	$CanvasLayer/SensorPanel/VBoxContainer/Sensor5
]

# 赛道参数
var track_radius = 40.0
var spawn_point = Vector3(40, 1, 0)

func _ready():
	# 实例化赛道
	var track = TrackScene.instantiate()
	add_child(track)
	
	# 获取赛道半径
	if track.get("radius"):
		track_radius = track.radius
		# 出生点设在右侧 (X+), 高度 1
		spawn_point = Vector3(track_radius, 1, 0)
	
	# 初始化随机网络
	for i in range(POPULATION_SIZE):
		var nn = NeuralNetwork.new()
		nn.setup(DEFAULT_LAYER_CONFIG)
		networks.append(nn)
		fitness_results.append(0.0)
	
	# 尝试加载上次保存的最好网络
	load_last_best_network()
		
	start_generation()

func start_generation():
	current_car_index = 0
	# 重置分数
	for i in range(POPULATION_SIZE):
		fitness_results[i] = 0.0
		
	spawn_next_car()

func spawn_next_car():
	# 如果所有车都跑完了，进化
	if current_car_index >= POPULATION_SIZE:
		evolve()
		return
		
	# 清理旧车
	if is_instance_valid(current_car):
		current_car.queue_free()
		
	# 实例化新车
	current_car = CarScene.instantiate()
	current_car.network = networks[current_car_index]
	current_car.position = spawn_point
	
	# 初始朝向：顺时针方向 (在 X+ 处，切线是 Z+)
	current_car.look_at(spawn_point + Vector3(0, 0, 10), Vector3.UP)
	
	add_child(current_car)
	
	# 重置状态
	current_car_time = 0.0
	total_angle = 0.0
	last_angle = atan2(current_car.position.z, current_car.position.x)

func _process(delta):
	if not is_instance_valid(current_car):
		return
		
	current_car_time += delta
	
	# --- 适应度计算 (绕圈进度) ---
	var current_pos = current_car.position
	var current_angle = atan2(current_pos.z, current_pos.x)
	var diff = current_angle - last_angle
	
	# 处理 -PI 到 PI 的跳变
	if diff < -PI: diff += TAU
	if diff > PI: diff -= TAU
	
	# 顺时针跑，diff 应该是正数 (Z 从 0 变大)
	total_angle += diff
	last_angle = current_angle
	
	# 分数 = 跑过的弧度 * 半径
	var current_fitness = total_angle * track_radius
	
	# 如果倒车太多，分数为负
	
	# --- 更新可视化 UI ---
	_update_visualization()
	
	# --- UI 更新 ---
	if label_info:
		label_info.text = "Gen: %d\nCar: %d / %d\nTime: %.1f s\nFitness: %.1f" % [
			generation, 
			current_car_index + 1, 
			POPULATION_SIZE, 
			current_car_time, 
			current_fitness
		]
	
	# --- 相机跟随 ---
	# 放置在车后上方
	var cam_target = current_car.global_position + Vector3(0, 8, 0) # 俯视
	# 或者稍微偏一点
	cam_target += current_car.global_transform.basis.z * -5.0 # 车后
	cam_target.y = 6.0
	
	camera.global_position = camera.global_position.lerp(cam_target, delta * 5.0)
	camera.look_at(current_car.global_position)
		
	# --- 结束条件检测 ---
	var is_dead = not current_car.is_alive
	
	# 超时强制结束
	if current_car_time > TIMEOUT:
		is_dead = true
		
	# 如果分数太低且时间过了一会儿 (防止一开始就不动)
	if current_car_time > 5.0 and current_fitness < 5.0:
		is_dead = true
		
	if is_dead:
		finish_current_car(current_fitness)

func finish_current_car(fitness: float):
	# 记录成绩
	fitness_results[current_car_index] = fitness
	current_car_index += 1
	spawn_next_car()

func evolve():
	# 1. 整理成绩
	var stats = []
	for i in range(POPULATION_SIZE):
		stats.append({
			"network": networks[i],
			"fitness": fitness_results[i]
		})
			
	# 降序排序
	stats.sort_custom(func(a, b): return a.fitness > b.fitness)
	
	print("Gen %d Best Fitness: %.2f" % [generation, stats[0].fitness])
	
	# 保存最好的网络
	save_best_network(stats[0].network, generation)
	
	# 2. 生成下一代网络
	var new_networks: Array[NeuralNetwork] = []
	
	# 精英保留 (前 4 名)
	new_networks.append(stats[0].network.copy())
	if POPULATION_SIZE > 1:
		new_networks.append(stats[1].network.copy())
	if POPULATION_SIZE > 2:
		new_networks.append(stats[2].network.copy())
	if POPULATION_SIZE > 3:
		new_networks.append(stats[3].network.copy())
	
	# 3. 繁殖策略
	# 策略 A: 交叉变异 (Crossover + Mutation) - 占大部分
	# 策略 B: 仅变异 (Mutation Only) - 针对优秀个体微调
	# 策略 C: 完全随机 (Random) - 引入新基因，防止局部最优
	
	while new_networks.size() < POPULATION_SIZE:
		var strategy_roll = randf()
		
		if strategy_roll < 0.1: 
			# 10% 概率：完全随机的新网络
			var nn = NeuralNetwork.new()
			nn.setup(DEFAULT_LAYER_CONFIG)
			new_networks.append(nn)
			
		elif strategy_roll < 0.4:
			# 30% 概率：单亲变异 (微调)
			# 倾向于选择较好的父代
			var p1 = _tournament_selection(stats)
			var child = p1.network.copy()
			# 根据代数调整变异率，后期可以稍微降低
			child.mutate(MUTATION_RATE)
			new_networks.append(child)
			
		else:
			# 60% 概率：双亲交叉 + 变异
			var p1 = _tournament_selection(stats)
			var p2 = _tournament_selection(stats)
			
			var child = NeuralNetwork.crossover(p1.network, p2.network)
			child.mutate(MUTATION_RATE)
			new_networks.append(child)
		
	networks = new_networks
	generation += 1
	start_generation()

func _tournament_selection(stats: Array):
	var idx1 = randi() % stats.size()
	var idx2 = randi() % stats.size()
	if stats[idx1].fitness > stats[idx2].fitness:
		return stats[idx1]
	else:
		return stats[idx2]

func _update_visualization():
	if not is_instance_valid(current_car):
		return
		
	# 1. 更新神经网络可视化
	if network_viz:
		network_viz.update_network(current_car.network, current_car.current_inputs, current_car.current_outputs)
		
	# 2. 更新传感器面板
	var inputs = current_car.current_inputs
	if inputs.size() >= 6: # 5 sensors + 1 speed
		# Sensors (0-4)
		for i in range(5):
			if i < sensor_bars.size():
				sensor_bars[i].value = inputs[i]
				
		# Speed (5)
		var speed_val = inputs[5]
		if speed_bar:
			speed_bar.value = speed_val
		if label_speed:
			label_speed.text = "Speed: %.2f" % (speed_val * 20.0) # 还原归一化前的速度

func save_best_network(network: NeuralNetwork, gen: int):
	var dir = DirAccess.open("res://")
	if not dir.dir_exists("saves"):
		dir.make_dir("saves")
	
	# 文件名：best_gen_001.tres
	var filename = "res://saves/best_gen_%03d.tres" % gen
	
	# 保存资源
	var error = ResourceSaver.save(network, filename)
	if error == OK:
		print("Saved best network to: " + filename)
	else:
		push_error("Error saving network: " + str(error))

func load_last_best_network():
	var dir = DirAccess.open("res://saves")
	if not dir:
		return # 目录不存在
		
	dir.list_dir_begin()
	var file_name = dir.get_next()
	var best_file = ""
	var max_gen = 0
	
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".tres") and file_name.begins_with("best_gen_"):
			# 解析代数
			var parts = file_name.trim_suffix(".tres").split("_")
			if parts.size() > 0:
				var gen_str = parts[parts.size() - 1]
				if gen_str.is_valid_int():
					var gen = gen_str.to_int()
					if gen > max_gen:
						max_gen = gen
						best_file = file_name
		file_name = dir.get_next()
		
	if best_file != "":
		var full_path = "res://saves/" + best_file
		var saved_net = ResourceLoader.load(full_path)
		if saved_net and saved_net is NeuralNetwork:
			# 检查加载的网络结构是否匹配当前配置
			# 如果不匹配，我们可以选择重置，或者报错
			# 这里简单地只检查层数是否一致，如果不一致则不加载
			if saved_net.layer_sizes != DEFAULT_LAYER_CONFIG:
				print("Saved network structure %s does not match config %s. Starting fresh." % [saved_net.layer_sizes, DEFAULT_LAYER_CONFIG])
				return
				
			print("Loaded best network from: " + full_path)
			generation = max_gen + 1
			
			# 应用到种群
			# 策略：第一个完全复制，其他的基于此变异
			networks[0] = saved_net.copy()
			
			for i in range(1, POPULATION_SIZE):
				var child = saved_net.copy()
				# 稍微变异一下，保持多样性，避免全部一样
				child.mutate(MUTATION_RATE)
				networks[i] = child
