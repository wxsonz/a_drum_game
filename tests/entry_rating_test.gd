extends Node
func _ready() -> void:
	var e := Library.entry_for("Gasshou Stabofe!")
	for k in e.courses:
		print(k, " official ", e.courses[k].lv, " rt ", e.courses[k].get("rt"))
	var json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://data/ratings.json")))
	print("file says Oni: ", json["Gasshou Stabofe!"]["Oni"])
	get_tree().quit()
