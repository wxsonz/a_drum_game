class_name TkcPos
extends RefCounted
## A position in a chart (game/CHART_FORMAT.md section 3), exact: a Vector4i
## (bar, beat, num, den). bar is 1-based, beat 0-based inside the bar, and num/den a fraction of
## one beat in lowest terms (num 0 means "on the beat", and then den is 1).
##
## Not 192 ticks a beat: the format allows every DEN up to 192 (1/5, 1/7, 1/11 ...), and a grid
## of 192 holds only the divisors of 192. A position that comes out of a pattern's cells can
## even have a DEN above 192 (1/13 of a beat + 1/16), so the type is a plain rational; only a
## position that is *written* in a file has to pass `writable`.

const BAR_CAP := 1024  ## bars run 1 .. BAR_CAP - 1 (core: MEASURE_CAP)
const DEN_MAX := 192  ## a written fraction's DEN
const SNAPS := [1, 2, 3, 4, 6, 8, 12, 16]  ## 1/N of a beat: the grids of snaps and patterns
const NONE := Vector4i(0, 0, 0, 1)  ## no position (bar 0 does not exist)
const START := Vector4i(1, 0, 0, 1)  ## 1:0


static func gcd(a: int, b: int) -> int:
	while b != 0:
		var t := a % b
		a = b
		b = t
	return a


## A position, its fraction reduced. num may be any size (it carries into beat; the bar is
## not carried: a bar's beat count depends on the meters, see `add`).
static func make(bar: int, beat: int, num: int = 0, den: int = 1) -> Vector4i:
	if num == 0:
		return Vector4i(bar, beat, 0, 1)
	var g := gcd(num, den)
	return Vector4i(bar, beat, num / g, den / g)


static func is_none(p: Vector4i) -> bool:
	return p.x == 0


## before (-1), equal (0) or after (1)
static func cmp(a: Vector4i, b: Vector4i) -> int:
	if a.x != b.x:
		return -1 if a.x < b.x else 1
	if a.y != b.y:
		return -1 if a.y < b.y else 1
	var l := a.z * b.w
	var r := b.z * a.w
	if l != r:
		return -1 if l < r else 1
	return 0


static func less(a: Vector4i, b: Vector4i) -> bool:
	return cmp(a, b) < 0


## "9:3" or "9:3+1/2": the file's spelling
static func text(p: Vector4i) -> String:
	if p.z == 0:
		return "%d:%d" % [p.x, p.y]
	return "%d:%d+%d/%d" % [p.x, p.y, p.z, p.w]


## True when the file may spell it: 0 < NUM < DEN <= 192 (or no fraction), the bar in range.
## The beat is checked against the bar's meter by the doc, not here.
static func writable(p: Vector4i) -> bool:
	if p.x < 1 or p.x >= BAR_CAP or p.y < 0:
		return false
	if p.z == 0:
		return p.w == 1
	return p.z > 0 and p.z < p.w and p.w <= DEN_MAX and gcd(p.z, p.w) == 1


## `p` moved on by an/ad of a beat (an >= 0, ad >= 1), over the bars' own beat counts
## (`beats[bar]`, see TkcDoc.beats_table). NONE when it leaves bar BAR_CAP - 1.
static func add(p: Vector4i, an: int, ad: int, beats: PackedInt32Array) -> Vector4i:
	var bar := p.x
	var beat := p.y + an / ad
	an = an % ad
	var num := p.z
	var den := p.w
	if an != 0:
		var common := den / gcd(den, ad) * ad
		var n := num * (common / den) + an * (common / ad)
		if n >= common:
			n -= common
			beat += 1
		if n == 0:
			num = 0
			den = 1
		else:
			var g := gcd(n, common)
			num = n / g
			den = common / g
	while bar < BAR_CAP and beat >= beats[bar]:
		beat -= beats[bar]
		bar += 1
	if bar >= BAR_CAP:
		return NONE
	return Vector4i(bar, beat, num, den)


## True when p lies on the 1/n grid (a multiple of 1/n of a beat from its beat start).
static func on_grid(p: Vector4i, n: int) -> bool:
	return p.z == 0 or n % p.w == 0


## Sorts positions' owners: `items` is an Array of Dictionaries with a Vector4i under `key`.
## An exact integer key (all fractions over one common denominator) sorts natively when it
## fits; anything else falls back to a comparator. Ties keep their order of arrival.
static func sort_by(items: Array, key: String) -> void:
	var n := items.size()
	if n < 2:
		return
	var common := 1
	for it in items:
		var q: Vector4i = it[key]
		if q.x >= BAR_CAP or q.y >= BAR_CAP:  # a position the checks will refuse: no packing
			common = 1 << 19
			break
		if common % q.w != 0:
			common = common / gcd(common, q.w) * q.w
			if common > 1 << 18:
				break
	if common <= 1 << 18 and n < 1 << 15:
		# bar 10 bits, beat 10 bits (a meter has at most 1000), fraction 18 bits, index 15 bits
		var keys := PackedInt64Array()
		keys.resize(n)
		for i in n:
			var p: Vector4i = items[i][key]
			var frac := 0 if p.z == 0 else p.z * (common / p.w)
			keys[i] = ((((p.x << 10 | p.y) << 18) | frac) << 15) | i
		keys.sort()
		var out := []
		out.resize(n)
		for i in n:
			out[i] = items[keys[i] & 0x7FFF]
		for i in n:
			items[i] = out[i]
		return
	var order := range(n)
	order.sort_custom(func(a, b):
		var c := cmp(items[a][key], items[b][key])
		return c < 0 or (c == 0 and a < b))
	var out := []
	for i in n:
		out.append(items[order[i]])
	for i in n:
		items[i] = out[i]


## The first index of `items` (sorted by `key`) whose position is not before `p`.
static func lower_bound(items: Array, key: String, p: Vector4i) -> int:
	var lo := 0
	var hi := items.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if cmp(items[mid][key], p) < 0:
			lo = mid + 1
		else:
			hi = mid
	return lo


## The first index whose position is after `p`.
static func upper_bound(items: Array, key: String, p: Vector4i) -> int:
	var lo := 0
	var hi := items.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if cmp(items[mid][key], p) <= 0:
			lo = mid + 1
		else:
			hi = mid
	return lo
