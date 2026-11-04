#!/usr/bin/env python3
"""Calibrates the rating (scripts/rating.gd) on the library and writes scripts/rating_table.gd.

  RATE_OUT=features.json godot --headless --path . --script res://tools/rate_dump.gd
  python3 tools/rating_calibrate.py features.json > scripts/rating_table.gd

What is calibrated (see docs/rating.md):
  * speed and stamina are put on the star scale: the median chart at each official Oni/Ura level
    fixes what a given speed or stamina "is worth" in stars (monotone, so a noisy level cannot
    bend the curve);
  * rhythm, colour, reading and special are percentiles among the Oni/Ura charts;
  * the combined number is mapped onto one star scale shared by all courses (median of the
    combined number at each official Oni/Ura level), so an Easy and an Oni chart are comparable
    and a harder course of a song never rates below an easier one by construction of the scale.
"""
import json, math, sys
import numpy as np

D = json.load(open(sys.argv[1]))
OU = [r for r in D if r['course'] in ('Oni', 'Ura') and 1 <= r['lv'] <= 10 and r['n'] < 8000]
ALL = [r for r in D if 1 <= r['lv'] <= 10 and r['n'] < 8000]
log1p = math.log1p


def speed_raw(r): return 0.6 * r['nps_p90'] + 0.28 * min(r['peak1'], 30)
def stam_raw(r): return 0.55 * min(r['sustain30'], 20) + 0.25 * min(r['sustain10'], 22)
def reading_raw(r):
    return (log1p(r['v_changes']) + 1.5 * log1p(r['bpm_changes']) + 2 * min(r['v_range'], 4)
            + 3 * r['odd_meter'] + 2 * log1p(r['branches']) + 5 * r['neg_frac'])
def special_raw(r): return max(0, min(r['balloon_hps'], 30) - 8) / 4 + max(0, r['longest_roll'] - 3) / 2


RH = [lambda r: r['grid_w'], lambda r: r['irregular'], lambda r: r['trip_frac'], lambda r: log1p(10 * r['off_frac']),
      lambda r: r['sub16_frac']]
CO = [lambda r: r['switch_fast_per_s'], lambda r: r['switch_fast_frac'], lambda r: r['variety'], lambda r: r['ka_frac']]


def zparams(parts):
    out = []
    for f in parts:
        a = np.array([f(r) for r in OU])
        out.append((float(a.mean()), float(a.std()) or 1.0))
    return out


RHZ, COZ = zparams(RH), zparams(CO)


def zmean(parts, zp, r): return float(np.mean([(f(r) - m) / s for f, (m, s) in zip(parts, zp)]))


def anchors(raw_fn, rows):
    """(x, level) anchors: median of raw_fn at each official level, monotone, ties merged."""
    xs, ys = [], []
    for L in range(1, 11):
        rs = [r for r in rows if int(r['lv']) == L]
        if len(rs) >= 8:
            xs.append(float(np.median([raw_fn(r) for r in rs]))); ys.append(float(L))
    out = [[xs[0], 1, [ys[0]]]]
    for x, y in zip(xs[1:], ys[1:]):
        out.append([x, 1, [y]])
        while len(out) > 1 and out[-2][0] >= out[-1][0]:
            b = out.pop(); a = out.pop()
            out.append([(a[0] * a[1] + b[0] * b[1]) / (a[1] + b[1]), a[1] + b[1], a[2] + b[2]])
    return [o[0] for o in out], [float(np.mean(o[2])) for o in out]


def to_star(ax, ay, v):
    px, py = [0.0] + ax, [0.0] + ay
    if v >= px[-1]:
        return py[-1] + (py[-1] - py[-2]) / (px[-1] - px[-2]) * (v - px[-1])
    return float(np.interp(v, px, py))


def quantiles(vals, n=101):
    a = np.sort(np.array(vals, float))
    return [float(np.quantile(a, i / (n - 1))) for i in range(n)]


def ecdf(q, v):
    """fraction of the population at or below v, from a 101-point quantile table"""
    return float(np.clip(np.interp(v, q, np.linspace(0, 1, len(q))), 0, 1))


SX, SY = anchors(speed_raw, OU)
TX, TY = anchors(stam_raw, OU)
Q = {
    'speed': quantiles([speed_raw(r) for r in OU]),
    'stamina': quantiles([stam_raw(r) for r in OU]),
    'rhythm': quantiles([zmean(RH, RHZ, r) for r in OU]),
    'colour': quantiles([zmean(CO, COZ, r) for r in OU]),
    'reading': quantiles([v for v in (reading_raw(r) for r in OU) if v > 0.5]),
    'special': quantiles([v for v in (special_raw(r) for r in OU) if v > 0]),
}
W_SPEED, W_STAM = 0.40, 0.60
W_RHYTHM, W_COLOUR, W_READING, W_SPECIAL = 1.0, 0.9, 0.6, 0.5


def factors(r):
    f = {'speed_star': to_star(SX, SY, speed_raw(r)), 'stam_star': to_star(TX, TY, stam_raw(r))}
    f['speed'] = ecdf(Q['speed'], speed_raw(r)); f['stamina'] = ecdf(Q['stamina'], stam_raw(r))
    f['rhythm'] = ecdf(Q['rhythm'], zmean(RH, RHZ, r)); f['colour'] = ecdf(Q['colour'], zmean(CO, COZ, r))
    rd = reading_raw(r); f['reading'] = ecdf(Q['reading'], rd) if rd > 0.5 else 0.0
    s = special_raw(r); f['special'] = ecdf(Q['special'], s) if s > 0 else 0.0
    return f


def composite(f):
    base = W_SPEED * f['speed_star'] + W_STAM * f['stam_star']
    # the complexity terms count in full on a hard base and fade out on an easy one (the
    # percentiles are against Oni/Ura charts, so an Easy chart is "simple" by comparison and
    # would otherwise be pulled below zero)
    g = min(1.0, max(0.15, base / 6.0))
    return base + g * (W_RHYTHM * (f['rhythm'] - 0.5) + W_COLOUR * (f['colour'] - 0.5)
                       + W_READING * f['reading'] + W_SPECIAL * f['special'])


for r in ALL:
    r['_c'] = composite(factors(r))
# one scale for every course, set by the Oni/Ura charts (an Easy chart is simply low on it)
CAL = anchors(lambda r: r['_c'], [r for r in ALL if r['course'] in ('Oni', 'Ura')])


def fmt(a, nd=4): return "[" + ", ".join(("%." + str(nd) + "f") % x for x in a) + "]"


print("# Written by tools/rating_calibrate.py from the library's %d charts. Do not edit; re-run it." % len(ALL))
print("class_name RatingTable")
print("extends RefCounted\n")
print("const SPEED := [%s, %s]  # speed index -> stars (anchors x, anchors y)" % (fmt(SX), fmt(SY, 2)))
print("const STAMINA := [%s, %s]" % (fmt(TX), fmt(TY, 2)))
print("const Z_RHYTHM := %s  # [mean, sd] of each part, over the Oni/Ura charts" % json.dumps([[round(m, 5), round(s, 5)] for m, s in RHZ]))
print("const Z_COLOUR := %s" % json.dumps([[round(m, 5), round(s, 5)] for m, s in COZ]))
print("const QUANTILES := {")
for k, v in Q.items():
    print('\t"%s": %s,' % (k, fmt(v, 4)))
print("}")
print("const WEIGHTS := {\"speed\": %s, \"stamina\": %s, \"rhythm\": %s, \"colour\": %s, \"reading\": %s, \"special\": %s}" % (W_SPEED, W_STAM, W_RHYTHM, W_COLOUR, W_READING, W_SPECIAL))
print("const CALIBRATION := [%s, %s]  # combined number -> stars, one scale for every course" % (fmt(CAL[0]), fmt(CAL[1], 2)))

# a report on stderr
oni = [r for r in ALL if r['course'] in ('Oni', 'Ura')]
ax, ay = CAL
o = np.array([to_star(ax, ay, r['_c']) for r in oni]); l = np.array([r['lv'] for r in oni])
print("Oni/Ura: corr with official %.3f, within 1 star %.0f%%, within 0.5 %.0f%%" % (
    np.corrcoef(o, l)[0, 1], 100 * np.mean(np.abs(o - l) <= 1), 100 * np.mean(np.abs(o - l) <= 0.5)), file=sys.stderr)
