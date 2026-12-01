extends Node
## The preview must come back to full volume after its end-of-preview fade (it used to stay near silent).
func _ready() -> void:
	var cat: Array = Catalog.new().open().songs  # the game's cached catalog (G-011): run the game once first
	var b := Browser.new()
	add_child(b)
	b.setup(cat.slice(0, 5))
	await get_tree().create_timer(2.5).timeout
	print("preview playing: ", b.preview.playing, " volume ", snappedf(b.preview.volume_db, 0.1), " dB")
	b.preview.seek(b.preview_start + Browser.PREVIEW_LEN - 0.3)  # just before the loop point
	await get_tree().create_timer(3.5).timeout
	print("after the loop point: playing ", b.preview.playing, " volume ", snappedf(b.preview.volume_db, 0.1), " dB, position ", snappedf(b.preview.get_playback_position() - b.preview_start, 0.1), " s past start")
	get_tree().quit()
