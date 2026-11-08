class_name Stretch
extends RefCounted
## A song at another tempo with its pitch kept (TEMPO on the speed), made once per song and speed by the
## bridge's time stretch (TaikoAudio.stretch: WSOLA, far cleaner than a pitch shift on the bus) on a
## worker, and kept for the last few. The stream is played at 1x: SongClock.stretched maps its
## position back to song time.

const KEEP := 2  ## stretched songs kept (a few minutes of 16-bit stereo each: tens of MB)

static var _cache := {}  ## "path|rate" -> AudioStreamWAV
static var _order: Array = []


static func _key(path: String, rate: float) -> String:
	return "%s|%.3f" % [path, rate]


## the stretched song if it's made already, else null
static func ready(path: String, rate: float) -> AudioStreamWAV:
	return _cache.get(_key(path, rate))


## the stretched song, made on a worker if it isn't yet (await it); null when the file can't be read
static func make(path: String, rate: float) -> AudioStreamWAV:
	var key := _key(path, rate)
	if _cache.has(key):
		return _cache[key]
	var box: Array = []
	var task := WorkerThreadPool.add_task(func(): box.append(TaikoAudio.stretch(path, rate)))
	var tree := Engine.get_main_loop() as SceneTree
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	var w: AudioStreamWAV = box[0] if not box.is_empty() else null
	if w != null:
		_cache[key] = w
		_order.append(key)
		while _order.size() > KEEP:
			_cache.erase(_order.pop_front())
	return w
