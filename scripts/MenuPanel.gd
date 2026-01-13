extends Panel

signal start_requested(track_type, network_file)
signal track_selected(track_type)

@onready var track_option = $VBoxContainer/OptionButton
@onready var network_option = $VBoxContainer/NetworkOption
@onready var start_button = $VBoxContainer/StartButton

func _ready():
	# Populate Track Options
	track_option.add_item("Circle", 0)
	track_option.add_item("Ellipse", 1)
	track_option.add_item("Trefoil", 2)
	track_option.add_item("S-Shape", 3)
	
	# Connect Track Selection
	track_option.item_selected.connect(_on_track_selected)
	
	# Populate Network Options
	_populate_network_list()
	
	# Connect Button
	start_button.pressed.connect(_on_start_button_pressed)

func _on_track_selected(index):
	var selected_track_id = track_option.get_item_id(index)
	emit_signal("track_selected", selected_track_id)

func _populate_network_list():
	network_option.clear()
	network_option.add_item("None (New Random Network)", 0)
	network_option.set_item_metadata(0, "")
	
	var files = []
	
	# Scan res://saves/ for .tres (Old format)
	var dir = DirAccess.open("res://saves")
	if dir:
		dir.list_dir_begin()
		var file_name = dir.get_next()
		while file_name != "":
			if not dir.current_is_dir() and (file_name.ends_with(".tres") or file_name.ends_with(".json")):
				files.append("res://saves/" + file_name)
			file_name = dir.get_next()
	
	# Scan res:// for .json (New format)
	dir = DirAccess.open("res://")
	if dir:
		dir.list_dir_begin()
		var file_name = dir.get_next()
		while file_name != "":
			if not dir.current_is_dir() and file_name.ends_with(".json") and file_name.begins_with("best_network_"):
				files.append("res://" + file_name)
			file_name = dir.get_next()
			
	# Sort files (newest first usually implies higher generation number, but simple string sort works for now)
	files.sort()
	files.reverse() # Show latest first
	
	for f in files:
		var name = f.get_file()
		network_option.add_item(name)
		network_option.set_item_metadata(network_option.item_count - 1, f)

func _on_start_button_pressed():
	var selected_track_id = track_option.get_selected_id()
	
	var selected_net_idx = network_option.get_selected_id()
	var network_file = network_option.get_item_metadata(selected_net_idx)
	
	emit_signal("start_requested", selected_track_id, network_file)
	hide() # Hide menu after start
