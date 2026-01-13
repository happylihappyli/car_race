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

# 赛道实例
var track_instance = null

@onready var label_info = $CanvasLayer/Label
@onready var camera = $Camera3D
@onready var menu_panel = $CanvasLayer/MenuPanel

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

# 状态控制
var is_training_started = false
var free_cam_angle_x = -45.0
var free_cam_angle_y = 0.0
var free_cam_dist = 60.0

func _ready():
	# 实例化赛道
	track_instance = TrackScene.instantiate()
	add_child(track_instance)
	
	# 获取赛道半径 (初始值)
	if track_instance.get("radius"):
		track_radius = track_instance.radius
		spawn_point = Vector3(track_radius, 1, 0)
	
	# 初始化随机网络
	for i in range(POPULATION_SIZE):
		var nn = NeuralNetwork.new()
		nn.setup(DEFAULT_LAYER_CONFIG)
		networks.append(nn)
		fitness_results.append(0.0)
	
	# 连接菜单信号
	if menu_panel:
		menu_panel.start_requested.connect(_on_start_requested)
		menu_panel.track_selected.connect(_on_track_selected_preview)
		# 确保菜单可见
		menu_panel.show()
		
	# 初始化相机位置 (自由视角)
	_update_free_camera()

func _on_track_selected_preview(track_type_id: int):
	# 预览模式下更新赛道
	if track_instance and track_instance.has_method("generate_track"):
		track_instance.track_type = track_type_id
		track_instance.generate_track()

func _process(delta):
	if not is_training_started:
		_process_free_camera(delta)
		return
		
	if not is_instance_valid(current_car):
		return
		return
		
	current_car_time += delta
	
	# --- 适应度计算 (从车本身获取) ---
	var current_fitness = current_car.fitness
	
	# --- 更新可视化 UI ---
	_update_visualization()
	
	# --- UI 更新 ---
	if label_info:
		label_info.text = "Gen: %d\nCar: %d / %d\nTime: %.1f s\nFitness: %.1f\nLaps: %d" % [
			generation, 
			current_car_index + 1, 
			POPULATION_SIZE, 
			current_car_time, 
			current_fitness,
			current_car.laps_completed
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
	_save_network_weights(stats[0].network, "res://best_network_gen_%d.json" % generation)
	_save_network_weights(stats[0].network, "res://best_network_latest.json")

	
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

func _save_network_weights(network: NeuralNetwork, file_path: String):
	var data = {
		"layer_sizes": network.layer_sizes,
		"weights": network.weights,
		"biases": network.biases
	}
	
	var json_string = JSON.stringify(data, "\t")
	var file = FileAccess.open(file_path, FileAccess.WRITE)
	if file:
		file.store_string(json_string)
		print("Saved network to " + file_path)
	else:
		push_error("Failed to save network to " + file_path)
