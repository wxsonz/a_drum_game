extends Node
func _ready() -> void:
	var s := TaikoSkin.open(Settings.root.path_join("taiko_sim/skins/Taiko.osk"))
	for k in ["taikohitcircle", "taikohitcircleoverlay", "taikobigcircle", "taikobigcircleoverlay", "taikohitcircleoverlay-0", "taiko-roll-middle", "taiko-roll-end", "approachcircle"]:
		var sp = s.imgs.get(k)
		print(k, " ", "-" if sp == null else "canvas %s box %s hd %s" % [Vector2(sp.w, sp.h), sp.box, sp.hd])
	get_tree().quit()
