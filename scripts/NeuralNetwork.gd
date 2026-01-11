class_name NeuralNetwork
extends Resource

# 导出变量以便在编辑器中查看或保存
# weights[layer_index][from_neuron_index][to_neuron_index]
@export var weights: Array = []
# biases[layer_index][neuron_index]
@export var biases: Array = []
# 存储每层的大小，例如 [6, 8, 8, 2]
@export var layer_sizes: Array[int] = []

# 为了兼容旧版本或方便访问，保留一些旧的变量名（可选，但这里我们彻底重构）
# 如果需要兼容旧的存档，可能需要写自定义的 _init 或 setter/getter，但这里假设我们从头开始或重新训练

# 初始化网络结构
# sizes: 包含每层节点数的数组，如 [6, 8, 2]
func setup(sizes: Array):
	# 确保类型转换正确
	layer_sizes.clear()
	for s in sizes:
		layer_sizes.append(int(s))
		
	weights = []
	biases = []
	
	# 从第一层到倒数第二层，创建连接到下一层的权重
	for i in range(layer_sizes.size() - 1):
		var from_size = layer_sizes[i]
		var to_size = layer_sizes[i+1]
		weights.append(_create_matrix(from_size, to_size))
		# 每一层（除了输入层）都有偏置，所以 biases[0] 对应 layer_sizes[1]
		biases.append(_create_array(to_size))

# 前向传播计算输出
func feed_forward(inputs: Array) -> Array:
	if inputs.size() != layer_sizes[0]:
		push_error("Input size mismatch: expected %d, got %d" % [layer_sizes[0], inputs.size()])
		return []
	
	var current_activations = inputs
	
	# 遍历每一层连接
	for layer_idx in range(weights.size()):
		var next_activations = []
		var w_matrix = weights[layer_idx]
		var b_vector = biases[layer_idx]
		var next_layer_size = layer_sizes[layer_idx + 1]
		var current_layer_size = layer_sizes[layer_idx]
		
		for j in range(next_layer_size):
			var sum = 0.0
			for i in range(current_layer_size):
				sum += current_activations[i] * w_matrix[i][j]
			sum += b_vector[j]
			next_activations.append(tanh(sum)) # 使用 tanh 激活函数
		
		current_activations = next_activations
	
	return current_activations

# 创建随机矩阵 (rows x cols)
func _create_matrix(rows: int, cols: int) -> Array:
	var matrix = []
	for i in range(rows):
		var row = []
		for j in range(cols):
			row.append(randf_range(-1.0, 1.0))
		matrix.append(row)
	return matrix

# 创建随机数组
func _create_array(size: int) -> Array:
	var arr = []
	for i in range(size):
		arr.append(randf_range(-1.0, 1.0))
	return arr

# 变异：随机微调权重和偏置
func mutate(mutation_rate: float, mutation_strength: float = 0.1):
	# 遍历所有层的权重
	for layer_idx in range(weights.size()):
		var w_matrix = weights[layer_idx]
		var rows = w_matrix.size()
		var cols = w_matrix[0].size()
		
		for i in range(rows):
			for j in range(cols):
				if randf() < mutation_rate:
					# 高斯分布式变异可能比均匀分布更好，但这里简单起见还是用范围
					w_matrix[i][j] += randf_range(-mutation_strength, mutation_strength)
					w_matrix[i][j] = clamp(w_matrix[i][j], -1.0, 1.0)
	
	# 遍历所有层的偏置
	for layer_idx in range(biases.size()):
		var b_vector = biases[layer_idx]
		for j in range(b_vector.size()):
			if randf() < mutation_rate:
				b_vector[j] += randf_range(-mutation_strength, mutation_strength)
				b_vector[j] = clamp(b_vector[j], -1.0, 1.0)

# 交叉：结合两个父代的权重
static func crossover(p1: NeuralNetwork, p2: NeuralNetwork) -> NeuralNetwork:
	var child = NeuralNetwork.new()
	child.setup(p1.layer_sizes.duplicate())
	
	# 遍历权重
	for layer_idx in range(p1.weights.size()):
		var w_matrix1 = p1.weights[layer_idx]
		var w_matrix2 = p2.weights[layer_idx]
		var child_matrix = child.weights[layer_idx]
		
		var rows = w_matrix1.size()
		var cols = w_matrix1[0].size()
		
		for i in range(rows):
			for j in range(cols):
				# 50% 概率选父代1，50% 选父代2
				if randf() > 0.5:
					child_matrix[i][j] = w_matrix1[i][j]
				else:
					child_matrix[i][j] = w_matrix2[i][j]
					
	# 遍历偏置
	for layer_idx in range(p1.biases.size()):
		var b_vec1 = p1.biases[layer_idx]
		var b_vec2 = p2.biases[layer_idx]
		var child_vec = child.biases[layer_idx]
		
		for j in range(b_vec1.size()):
			if randf() > 0.5:
				child_vec[j] = b_vec1[j]
			else:
				child_vec[j] = b_vec2[j]
				
	return child

# 复制当前网络
func copy() -> NeuralNetwork:
	var nn = NeuralNetwork.new()
	nn.setup(layer_sizes.duplicate())
	nn.weights = weights.duplicate(true)
	nn.biases = biases.duplicate(true)
	return nn
