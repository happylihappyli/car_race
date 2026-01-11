class_name NetworkVisualizer
extends Control

var network: NeuralNetwork
var inputs: Array = []
var outputs: Array = []

# 配置参数
const LAYER_SPACING = 120.0 # 稍微减小间距以适应更多层
const NODE_SPACING = 25.0   # 稍微减小节点间距
const NODE_RADIUS = 6.0
const POSITIVE_COLOR = Color(0.2, 0.8, 0.2) # Green for positive weights/activations
const NEGATIVE_COLOR = Color(0.8, 0.2, 0.2) # Red for negative
const LINE_WIDTH_SCALE = 1.5

func update_network(net: NeuralNetwork, current_inputs: Array, current_outputs: Array):
	network = net
	inputs = current_inputs
	outputs = current_outputs
	queue_redraw()

func _draw():
	if not network or network.layer_sizes.size() == 0:
		return
		
	var start_x = 30.0
	var start_y = size.y / 2.0
	
	# 计算每一层的位置
	var layers = network.layer_sizes
	var layer_positions = []
	
	for i in range(layers.size()):
		var layer_count = layers[i]
		var layer_height = (layer_count - 1) * NODE_SPACING
		var layer_start_y = start_y - layer_height / 2.0
		var positions = []
		for j in range(layer_count):
			positions.append(Vector2(start_x + i * LAYER_SPACING, layer_start_y + j * NODE_SPACING))
		layer_positions.append(positions)
		
	# 绘制连接线 (Weights)
	# network.weights[layer_idx][from][to]
	for layer_idx in range(network.weights.size()):
		var w_matrix = network.weights[layer_idx]
		var from_positions = layer_positions[layer_idx]
		var to_positions = layer_positions[layer_idx + 1]
		
		var rows = w_matrix.size()
		var cols = w_matrix[0].size()
		
		for i in range(rows):
			for j in range(cols):
				var weight = w_matrix[i][j]
				# 优化：只绘制绝对值足够大的权重，避免绘制太多线
				if abs(weight) > 0.1:
					_draw_connection(from_positions[i], to_positions[j], weight)
			
	# 绘制节点 (Neurons)
	for i in range(layers.size()):
		var layer_count = layers[i]
		var is_input = (i == 0)
		var is_output = (i == layers.size() - 1)
		
		for j in range(layer_count):
			var pos = layer_positions[i][j]
			var val = 0.0
			var is_active_val = false
			
			if is_input:
				if j < inputs.size():
					val = inputs[j]
					is_active_val = true
			elif is_output:
				if j < outputs.size():
					val = outputs[j]
					is_active_val = true
			
			_draw_node(pos, val, is_active_val)
			
			# 绘制标签
			if is_input:
				var label = ""
				if j < 5: label = "S%d" % (j+1)
				elif j == 5: label = "Vel"
				draw_string(ThemeDB.fallback_font, pos - Vector2(25, -4), label, HORIZONTAL_ALIGNMENT_RIGHT, -1, 10)
			elif is_output:
				var label = ""
				if j == 0: label = "Steer"
				elif j == 1: label = "Accel"
				draw_string(ThemeDB.fallback_font, pos + Vector2(10, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)

func _draw_connection(from: Vector2, to: Vector2, weight: float):
	var color = POSITIVE_COLOR if weight > 0 else NEGATIVE_COLOR
	color.a = clamp(abs(weight), 0.1, 0.8) # 透明度代表权重大小
	var width = clamp(abs(weight) * LINE_WIDTH_SCALE, 0.5, 3.0)
	draw_line(from, to, color, width)

func _draw_node(pos: Vector2, value: float, has_value: bool):
	var color = Color.GRAY
	if has_value:
		color = POSITIVE_COLOR if value > 0 else NEGATIVE_COLOR
		color.a = clamp(abs(value), 0.3, 1.0)
	else:
		color = Color(0.5, 0.5, 0.5, 0.5)
		
	draw_circle(pos, NODE_RADIUS, color)
	draw_circle(pos, NODE_RADIUS, Color.WHITE, false, 1.0) # 描边
