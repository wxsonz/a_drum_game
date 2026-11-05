class_name TkcNum
extends RefCounted
## Decimals as a .tkc spells them (game/CHART_FORMAT.md 6b: plain digits, no exponent), exact.
##
##   TkcNum.text(x)   the shortest plain decimal that a correctly rounded reader turns back into
##                    exactly x: the digits Python's repr gives, written plain (`1000000`, not
##                    `1e+06`). A TJA or osu! export spells its numbers with it too.
##   TkcNum.parse(s)  that reader: the double s spells, correctly rounded, ties to even.
##
## The .tkc is read by the core, whose decimal reader is exact (core/lib/lib_num.c), so a spelling
## only counts when it reads back as the same double there. Godot's String.to_float is not that
## reader (it can sit an ulp off) and str() need not round to the shortest form, so neither
## decides anything here: both guesses are settled by one test in integers alone.
##
## A double is `mant * 2^exp` exactly, so it has a finite decimal expansion (for exp below zero,
## `mant * 5^-exp / 10^-exp`). A decimal reads back as x when it lies between the midpoints to
## x's two neighbours, and on a midpoint when x's mantissa is even (the reader's ties to even).
## The exact expansion rounded to the fewest significant digits (half to even) that still passes
## is the shortest spelling: any shorter spelling is a decimal of fewer digits, and a decimal of
## fewer digits is a coarser grid, whose nearest point the search has already refused.

const LIMB := 1000000000  ## a big number is 9-digit limbs, lowest first
const CHUNK := {2: 30, 5: 12, 10: 9}  ## a limb times CHUNK's factor stays inside 64 bits
const FACTOR := {2: 1073741824, 5: 244140625, 10: 1000000000}
const MAX_DIGITS := 17  ## a double's shortest spelling never needs more
const MEMO_MAX := 4096  ## spellings kept: the maker's drawing asks for the same numbers again
const MAX_BITS := 0x7FEFFFFFFFFFFFFF  ## the largest finite double
const ALL_BITS := 0x7FFFFFFFFFFFFFFF  ## every bit but the sign


static var _memo := {}  ## text(x) by the bits of x: a chart's numbers are asked for every frame


## The shortest plain decimal a correctly rounded reader turns back into x.
static func text(x: float) -> String:
	var key := _pattern(x)
	var kept = _memo.get(key)
	if kept != null:
		return kept
	var out := _spell(x)
	if _memo.size() >= MEMO_MAX:
		_memo.clear()
	_memo[key] = out
	return out


static func _spell(x: float) -> String:
	if is_nan(x) or is_inf(x):
		return str(x)
	if x == 0.0:
		return "0"
	var sign := "-" if x < 0.0 else ""
	var a := absf(x)
	# 1. the exact value, as digits and a power of ten
	var ex := _exact(_bits(a))
	var digits: String = ex[0]
	var e10: int = ex[1]
	# 2. the fewest digits that still read back as a. Reading back holds for a digit count only
	#    once it holds for more of them (the finer grid of digits holds the coarser one's
	#    points), so this is a bisection: the exact expansion at the end always reads back
	var lo := 1
	var hi: int = mini(MAX_DIGITS, digits.length())
	while lo < hi:
		var mid: int = (lo + hi) / 2
		var r := _rounded(digits, e10, mid)
		var q: String = r[0]
		var qe: int = r[1]
		if _reads_back(q.to_int(), qe, a):
			hi = mid
		else:
			lo = mid + 1
	var best := _rounded(digits, e10, lo)
	return sign + _plain(best[0], best[1])


## The double a plain decimal spells, correctly rounded (ties to even), or null when `s` is not a
## decimal of section 6b: digits, then optionally a . and digits; no sign, no exponent.
static func parse(s: String) -> Variant:
	var dot := s.find(".")
	if dot >= 0 and s.find(".", dot + 1) >= 0:
		return null
	var whole := s if dot < 0 else s.substr(0, dot)
	var frac := "" if dot < 0 else s.substr(dot + 1)
	if whole == "" or not _digits(whole):
		return null
	if dot >= 0 and (frac == "" or not _digits(frac)):
		return null
	# 1. the value as a whole number and a power of ten
	var d := whole + frac
	while d.length() > 1 and d.begins_with("0"):
		d = d.substr(1)
	var m := _big_digits(d)
	if _zero(m):
		return 0.0
	var e10 := -frac.length()
	# 2. a start a few ulps away: the first 15 digits are a whole number a double holds exactly,
	#    the rest of the digits and the power of ten are one rounding each
	var head := d.substr(0, mini(d.length(), 15))
	var near := float(head.to_int()) * pow(10.0, float(e10 + d.length() - head.length()))
	var bits := _bits(near)
	if bits >= MAX_BITS:
		return _search(m, e10)  # inf, or past the largest double
	# 3. step to the neighbours from the start; with 200 steps spent, the bisection takes over,
	#    which is always right, so this only ever saves time
	var steps := 0
	while steps < 200 and bits < MAX_BITS and _over(m, e10, bits):
		bits += 1
		steps += 1
	while steps < 200 and bits > 0 and _under(m, e10, bits):
		bits -= 1
		steps += 1
	if steps >= 200:
		return _search(m, e10)
	# 4. the nearer neighbour, or the even one halfway between them
	var half := _mid(bits)
	var c := _cmp(m, e10, half[0], half[1])
	if c > 0:
		return _double(bits + 1)
	if c < 0 or (bits & 1) == 0:
		return _double(bits)
	return _double(bits + 1)


## The double a typed field spells, read the way the core reads it: an optional sign, then
## the decimal parse reads (a maker's BPM, offset, scroll, a curve handle). null when `s`
## is not a number at all, and to_float for the spellings parse does not take ("1e3"): the
## caller's own check and fallback stay what they were, only the double differs.
static func typed(s: String) -> Variant:
	var v := s.strip_edges()
	if v == "":
		return null
	var neg := v.begins_with("-")
	var x = parse(v.substr(1) if neg or v.begins_with("+") else v)
	if x == null:
		return v.to_float() if v.is_valid_float() else null
	return -x if neg else x


## The value above the double `bits`?
static func _over(m: Array, e10: int, bits: int) -> bool:
	var p := _parts(bits)
	return _cmp(m, e10, p[0], p[1]) > 0


## The value below the double `bits`?
static func _under(m: Array, e10: int, bits: int) -> bool:
	var p := _parts(bits)
	return _cmp(m, e10, p[0], p[1]) < 0


## The double nearest the value by plain bisection over the positive bit patterns, which count up
## with their values; INF when the value is above every finite double. The one path always right.
static func _search(m: Array, e10: int) -> Variant:
	var top := _parts(MAX_BITS)
	if _cmp(m, e10, top[0], top[1]) > 0:
		return INF
	var lo := 0
	var hi := MAX_BITS
	while hi - lo > 1:
		var mid: int = lo + (hi - lo) / 2
		var p := _parts(mid)
		if _cmp(m, e10, p[0], p[1]) <= 0:
			hi = mid
		else:
			lo = mid
	var half := _mid(lo)
	var c := _cmp(m, e10, half[0], half[1])
	if c > 0:
		return _double(hi)
	if c < 0 or (lo & 1) == 0:
		return _double(lo)
	return _double(hi)


# ---------- a double's exact decimal expansion ----------

## [digits, e10] with no leading or trailing zero: the exact value is digits * 10^e10.
static func _exact(bits: int) -> Array:
	var p := _parts(bits)
	var m := _big(p[0])
	var e := 0
	if p[1] >= 0:
		_pow(m, 2, p[1])
	else:
		_pow(m, 5, -p[1])
		e = p[1]
	var s := _text(m)
	while s.length() > 1 and s.ends_with("0"):
		s = s.substr(0, s.length() - 1)
		e += 1
	return [s, e]


## The expansion rounded to n significant digits, half to even: [digits, e10], trailing zeros gone.
static func _rounded(digits: String, e10: int, n: int) -> Array:
	var len := digits.length()
	if n >= len:
		return [digits, e10]
	var keep := digits.substr(0, n)
	var rest := digits.substr(n)
	var up := false
	var first := rest.unicode_at(0)
	if first > 53:  # past 5: round up
		up = true
	elif first == 53:  # a 5: past it a digit that is not 0 rounds up, else half to even
		if rest.length() > 1 and rest.substr(1).replace("0", "") != "":
			up = true
		else:
			up = (keep.unicode_at(n - 1) - 48) % 2 == 1
	if up:
		keep = _plus_one(keep)
	var e := e10 + (len - n)
	while keep.length() > 1 and keep.ends_with("0"):
		keep = keep.substr(0, keep.length() - 1)
		e += 1
	return [keep, e]


## The decimal string of digits * 10^e10, plain (no exponent).
static func _plain(digits: String, e10: int) -> String:
	var point: int = digits.length() + e10
	if point <= 0:
		return "0." + "0".repeat(-point) + digits
	if point >= digits.length():
		return digits + "0".repeat(point - digits.length())
	return digits.substr(0, point) + "." + digits.substr(point)


## Does q * 10^e read back as x?
static func _reads_back(q: int, e: int, x: float) -> bool:
	var bits := _bits(x)
	var mant: int = _parts(bits)[0]
	var low := _mid(bits - 1)
	var high := _mid(bits)
	var below := _cmp(_big(q), e, low[0], low[1])
	var above := _cmp(_big(q), e, high[0], high[1])
	if below < 0 or above > 0:
		return false
	if below == 0 or above == 0:
		return (mant & 1) == 0  # a tie goes to the even mantissa
	return true


# ---------- the bits of a double ----------

## The value of a positive double as [mant, exp]: value = mant * 2^exp, mant an integer below 2^53.
static func _parts(bits: int) -> Array:
	var exp := (bits >> 52) & 0x7FF
	var frac := bits & 0xFFFFFFFFFFFFF
	if exp == 0:
		return [frac, -1074]
	return [frac + 0x10000000000000, exp - 1075]


## The value halfway from bits to bits + 1, as [mant, exp].
static func _mid(bits: int) -> Array:
	var a := _parts(bits)
	var b := _parts(bits + 1)
	var p: int = mini(a[1], b[1])
	var m: int = a[0] * (1 << (a[1] - p)) + b[0] * (1 << (b[1] - p))
	return [m, p - 1]


## Every bit of x, sign included: the key text() remembers a value by.
static func _pattern(x: float) -> int:
	var b := PackedByteArray()
	b.resize(8)
	b.encode_double(0, x)
	return b.decode_s64(0)


static func _bits(x: float) -> int:
	return _pattern(x) & ALL_BITS


static func _double(bits: int) -> float:
	var b := PackedByteArray()
	b.resize(8)
	b.encode_s64(0, bits)
	return b.decode_double(0)


# ---------- big integers: 9-digit limbs ----------

## a * 10^e against k * 2^p: -1, 0 or 1 (both sides start above zero).
static func _cmp(a: Array, e: int, k: int, p: int) -> int:
	var l := a.duplicate()
	var r := _big(k)
	_pow(l, 10, maxi(e, 0))
	_pow(l, 2, maxi(-p, 0))
	_pow(r, 10, maxi(-e, 0))
	_pow(r, 2, maxi(p, 0))
	return _order(l, r)


static func _big(v: int) -> Array:
	var a: Array = []
	if v == 0:
		return [0]
	while v > 0:
		a.append(v % LIMB)
		@warning_ignore("integer_division")
		v = v / LIMB
	return a


static func _big_digits(s: String) -> Array:
	var a: Array = []
	var i := s.length()
	while i > 0:
		var j := maxi(i - 9, 0)
		a.append(int(s.substr(j, i - j)))
		i = j
	_trim(a)
	return a


## a * base^n, a limb times a chunk's factor staying inside 64 bits.
static func _pow(a: Array, base: int, n: int) -> void:
	while n > 0:
		var step: int = mini(n, CHUNK[base])
		_mul(a, int(pow(base, step)) if step < CHUNK[base] else FACTOR[base])
		n -= step


static func _mul(a: Array, k: int) -> void:
	var carry := 0
	for i in a.size():
		var v: int = a[i] * k + carry
		a[i] = v % LIMB
		@warning_ignore("integer_division")
		carry = v / LIMB
	if carry > 0:
		a.append(carry)


static func _order(a: Array, b: Array) -> int:
	_trim(a)
	_trim(b)
	if a.size() != b.size():
		return -1 if a.size() < b.size() else 1
	for i in range(a.size() - 1, -1, -1):
		if a[i] != b[i]:
			return -1 if a[i] < b[i] else 1
	return 0


static func _trim(a: Array) -> void:
	while a.size() > 1 and a[a.size() - 1] == 0:
		a.remove_at(a.size() - 1)


static func _zero(a: Array) -> bool:
	return a.size() == 1 and a[0] == 0


static func _text(a: Array) -> String:
	_trim(a)
	var out := str(a[a.size() - 1])
	for i in range(a.size() - 2, -1, -1):
		out += str(a[i]).lpad(9, "0")
	return out


# ---------- small string steps ----------

static func _plus_one(s: String) -> String:
	var i := s.length() - 1
	while i >= 0 and s.unicode_at(i) == 57:  # a 9 goes to 0 and carries
		i -= 1
	if i < 0:
		return "1" + "0".repeat(s.length())
	return s.substr(0, i) + char(s.unicode_at(i) + 1) + "0".repeat(s.length() - i - 1)


static func _digits(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if c < 48 or c > 57:
			return false
	return s != ""
