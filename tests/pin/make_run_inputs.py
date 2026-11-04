#!/usr/bin/env python3
"""tests/pin/make_run_inputs.py: writes chart.tja, replay.txt and fields.txt of every
tests/game/pin_run_*/ (the inputs; expected.dump comes from make_run_pins.sh, from the OLD code).
Run it from anywhere. It is only needed to change a pin: the files it writes are committed.

All pin charts are 120 BPM, 4/4: a measure is 2 s. The replay has a CMD_TIME every 4 ticks
(a 60 Hz frame, 16 ms) and CMD_HITs at the tick after their audio time; a hit is placed by the
chart time it aims at and its error in real seconds (+ = late), so the pins read like the
numbers in the old game: audio_s = t + err * speed - chart_offset + offset_ms / 1000 * speed.
"""
import math
import os

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game"))
DT = 0.004
MEASURE = 2.0
LEAD = 2.0
END_PAD = 1.0
OVER_PAD = 0.5


def num(x):
    s = "%.9f" % x
    s = s.rstrip("0")
    return s + "0" if s.endswith(".") else s


def notes_of(measures):
    """[(t, char)] of a chart written as a list of measure strings (no branches); '0' skipped"""
    out = []
    for m, text in enumerate(measures):
        text = text.rstrip(",")
        for i, ch in enumerate(text):
            if ch != "0":
                out.append((m * MEASURE + MEASURE * i / len(text), ch))
    return out


def hits_of(notes):
    return [(t, ch) for t, ch in notes if ch in "1234"]


COLOR = {"1": "don", "2": "ka", "3": "don", "4": "ka"}


class Pin:
    def __init__(self, name, chart, total_s, course="Oni", level=7, chart_offset=0.0, frm=1,
                 to=0, speed=1.0, offset_ms=0, extra_lead=0.0, alternate=0, autoplay=0,
                 header=""):
        self.name = name
        self.chart = chart
        self.total_s = total_s
        self.course = course
        self.level = level
        self.chart_offset = chart_offset
        self.frm, self.to, self.speed = frm, to, speed
        self.offset_ms = offset_ms
        self.extra_lead = extra_lead
        self.alternate, self.autoplay = alternate, autoplay
        self.header = header
        self.hits = []  # (audio_s, color, hand)
        self.stop_audio = None
        self.start_s = (frm - 1) * MEASURE - (LEAD + extra_lead)
        self.start_audio = self.start_s - chart_offset

    def tick_of(self, audio):
        return max(1, math.ceil((audio - self.start_audio) / (DT * self.speed) - 1e-9))

    def press(self, t, err, color, hand):
        """a key at chart time t + err (err in real seconds)"""
        audio = t + err * self.speed - self.chart_offset + self.offset_ms / 1000.0 * self.speed
        self.hits.append((audio, color, hand))

    def end_s(self):
        if self.to > 0:
            return self.to * MEASURE
        return self.total_s + END_PAD

    def write(self):
        d = os.path.join(ROOT, self.name)
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "chart.tja"), "w") as f:
            f.write("// %s (made for the test)\nTITLE:%s\nBPM:120\nOFFSET:%s\n%sCOURSE:%s\nLEVEL:%s\n#START\n%s#END\n"
                    % (self.name, self.name, num(self.chart_offset), self.header, self.course,
                       self.level, self.chart))
        with open(os.path.join(d, "fields.txt"), "w") as f:
            f.write("view.has_result view.result.\n")
        lines = [(0, 0, "CMD_START %s %d %d %s %d %s %d %d" % (
            self.course, self.frm, self.to, num(self.speed), self.offset_ms,
            num(self.extra_lead), self.alternate, self.autoplay))]
        if self.stop_audio is not None:
            last = self.tick_of(self.stop_audio)
            lines.append((last, 3, "CMD_STOP"))
            last += 8
        else:
            over = self.end_s() + OVER_PAD + 0.05
            last = math.ceil((over - self.start_s) / (DT * self.speed) / 4.0) * 4
        for tick in range(4, last + 1, 4):
            lines.append((tick, 1, "CMD_TIME " + num(self.start_audio + tick * DT * self.speed)))
        for audio, color, hand in sorted(self.hits):
            tick = self.tick_of(audio)
            if self.stop_audio is not None and tick >= self.tick_of(self.stop_audio):
                continue
            lines.append((tick, 2, "CMD_HIT %s %s %s" % (color, hand, num(audio))))
        lines.append((last, 1, "CMD_TIME " + num(self.start_audio + last * DT * self.speed)))
        lines = sorted(set(lines), key=lambda l: (l[0], l[1], l[2]))
        with open(os.path.join(d, "replay.txt"), "w") as f:
            f.write("build pin\nseed 0\nchart chart.tja\n")
            for tick, _, text in lines:
                f.write("%d %s\n" % (tick, text))


def script(pin, notes, plan, hands="RL"):
    """plan: {note index: (err, [color], [hand]) or [such, ...] for several presses, or None (a miss)}.
    Notes with no entry are hit on time with the right colour, hands alternating R L."""
    hs = hits_of(notes)
    for i, (t, ch) in enumerate(hs):
        p = plan.get(i, (0.0,))
        if p is None:
            continue
        for q in (p if isinstance(p, list) else [p]):
            err = q[0]
            color = q[1] if len(q) > 1 and q[1] else COLOR[ch]
            hand = q[2] if len(q) > 2 else hands[i % 2]
            pin.press(t + (q[3] if len(q) > 3 else 0.0), err, color, hand)


def main():
    pins = []

    # ---- grades: GOOD / OK / BAD / miss, early and late, wrong colour, ghosts. A fail.
    ms = ["1212,", "3434,", "1122,", "2211,", "1111,"]
    p = Pin("pin_run_grades", "\n".join(ms) + "\n", 10.0, level=7)
    n = notes_of(ms)
    script(p, n, {
        0: (0.0,), 1: (-0.020,), 2: (0.024,), 3: (-0.060,), 4: (0.074,),
        5: (0.100,), 6: (0.0, "ka"), 7: None,
        8: [(-0.2, None, "R", 0.0), (0.01,)],
        9: [(-0.30, None, "L"), (-0.15, None, "L"), (0.03,)],
        10: (0.0,), 11: [(-0.01,), (0.12, None, "L", 0.5)],
        12: (-0.090,), 13: (0.0,), 14: (0.070, None, "-"), 15: None, 16: None,
        17: (0.0,), 18: None, 19: None,
    })
    pins.append(p)

    # ---- clear: Easy (clear line 60), mostly GOOD, a few OK; a hit with no hand
    ms = ["1212,", "1122,", "3434,", "1111,", "2222,"]
    p = Pin("pin_run_clear", "\n".join(ms) + "\n", 10.0, course="Easy", level=3)
    n = notes_of(ms)
    script(p, n, {1: (0.013,), 2: (-0.021,), 5: (0.048,), 9: (-0.066,), 13: (0.004, None, "-"),
                  17: (0.019,), 19: (0.0,), 6: (-0.008,), 11: (0.025,)})
    pins.append(p)

    # ---- slips: alternate on; free notes (a long rest, after a roll); a slip, a wrong hand, a miss
    ms = ["1212,", "1000,", "1000,", "5008,", "1212,"]
    p = Pin("pin_run_slips", "\n".join(ms) + "\n", 10.0, alternate=1)
    n = notes_of(ms)
    script(p, n, {
        # idx: 0 R, 1 L, 2 expects R but L (slip), 3 R, 4 L
        2: (0.0, None, "L"),
        # 5 is free after a rest (either hand), 6 free after the roll
        5: (0.0, None, "R"), 6: (0.0, None, "R"), 7: (0.01, None, "R"),
        8: None, 9: (0.0, None, "L"),
    })
    pins.append(p)

    # ---- rolls: hits in a roll and a big roll, a press after one (a ghost), a note inside a roll
    ms = ["5008,", "6008,", "1000,", "1000,", "5108,", "1000,"]
    p = Pin("pin_run_rolls", "\n".join(ms) + "\n", 12.0)
    for k in range(6):
        p.press(0.1 + 0.2 * k, 0.0, "don" if k % 2 == 0 else "ka", "RL"[k % 2])
    for k in range(10):
        p.press(2.1 + 0.12 * k, 0.0, "don", "RL"[k % 2])
    p.press(3.6, 0.0, "don", "R")  # after the big roll: far too early for the note at 4.0
    p.press(4.0, 0.01, "don", "R")
    p.press(6.0, 0.0, "don", "R")
    p.press(8.2, 0.0, "ka", "L")
    p.press(8.5, 0.0, "don", "R")  # inside the roll, aimed at the note at 8.5: the roll takes it
    p.press(8.8, 0.0, "don", "L")
    p.press(10.0, 0.0, "don", "R")
    pins.append(p)

    # ---- balloons: one popped (and a hit after it), one not popped (ka ignored), one popped to the count
    ms = ["7008,", "7008,", "1000,", "9008,", "1000,"]
    p = Pin("pin_run_balloons", "\n".join(ms) + "\n", 10.0, header="BALLOON:5 8 2\n")
    for k in range(6):
        p.press(0.1 + 0.2 * k, 0.0, "don", "RL"[k % 2])
    p.press(0.8, 0.0, "ka", "L")
    for k in range(3):
        p.press(2.2 + 0.3 * k, 0.0, "don", "RL"[k % 2])
    p.press(2.5, 0.0, "ka", "L")
    p.press(3.0, 0.0, "ka", "R")
    p.press(4.0, 0.0, "don", "R")
    p.press(6.4, 0.0, "don", "R")
    p.press(6.8, 0.0, "don", "L")
    p.press(8.0, 0.0, "don", "R")
    pins.append(p)

    # ---- range: from 2 to 3 at speed 1, a lead-in on top, the player's offset_ms
    ms = ["1212,", "1122,", "2121,", "1111,", "2222,"]
    p = Pin("pin_run_range", "\n".join(ms) + "\n", 10.0, frm=2, to=3, offset_ms=15,
            extra_lead=0.5, alternate=1)
    n = notes_of(ms)
    script(p, n, {5: (-0.03,), 6: (0.05,), 7: (0.1,), 9: (0.0, "don"), 10: None, 11: (0.02,)})
    # a hit before the span and one after it: nothing to judge
    p.press(1.0, 0.0, "don", "R")
    p.press(6.2, 0.0, "don", "R")
    pins.append(p)

    # ---- slow: speed 0.5; windows are in real seconds; the rest rule counts real seconds
    ms = ["1212,", "1010,", "2121,", "1111,"]
    p = Pin("pin_run_slow", "\n".join(ms) + "\n", 8.0, speed=0.5, alternate=1)
    n = notes_of(ms)
    script(p, n, {0: (0.0,), 1: (0.02,), 2: (-0.05,), 4: (0.0, None, "L"), 5: (0.0, None, "L"),
                  6: None, 8: (0.07,), 9: (-0.1,), 11: (0.04,)})
    pins.append(p)

    # ---- fast: speed 1.5, a chart OFFSET, the player's offset_ms
    ms = ["1212,", "3434,", "1122,", "2211,"]
    p = Pin("pin_run_fast", "\n".join(ms) + "\n", 8.0, speed=1.5, chart_offset=-0.35,
            offset_ms=-20, level=9)
    n = notes_of(ms)
    script(p, n, {0: (0.0,), 1: (0.03,), 2: (-0.02,), 3: None, 4: (0.06,), 5: (0.0, "don"),
                  7: (0.01,), 8: (-0.1,), 9: (0.0,), 12: (0.025,)})
    pins.append(p)

    # ---- esc: CMD_STOP in the middle of the run (a forfeit)
    ms = ["1212,", "1212,", "1212,", "1212,"]
    p = Pin("pin_run_esc", "\n".join(ms) + "\n", 8.0)
    n = notes_of(ms)
    script(p, n, {2: (0.02,), 4: (-0.04,), 6: (0.0, "ka")})
    p.stop_audio = 5.2  # after note 6 (t 5.0 is hit at 4.0 + 2*0.5), before 7
    p.hits = [h for h in p.hits if h[0] < p.stop_audio]
    p.press(5.4, 0.0, "don", "R")  # after the stop: ignored
    pins.append(p)

    # ---- autoplay: from 2 to 4, alternate; big notes, a roll, no balloons
    ms = ["1212,", "3434,", "5008,", "1122,", "1111,"]
    p = Pin("pin_run_auto", "\n".join(ms) + "\n", 10.0, frm=2, to=4, alternate=1, autoplay=1)
    pins.append(p)

    # ---- branch p: three groups, decided M, then E, then N
    ch, hits = branch_p()
    p = Pin("pin_run_branch_p", ch, 26.0, alternate=1)
    for i, (t, c, e) in enumerate(hits):
        p.press(t, e, c, "RL"[i % 2])
    pins.append(p)

    ch, presses = branch_r()
    p = Pin("pin_run_branch_r", ch, 20.0)
    for t, c, e, h in presses:
        p.press(t, e, c, h)
    pins.append(p)

    for p in pins:
        p.write()
    print("make_run_inputs: %d pins" % len(pins))


def branch_p():
    """m1 m2 | G1 (2 measures a route: N 2 notes, E 4, M 8 a measure) | m5 m6 | G2 | m9 m10 | G3 | m13
    p,70,90. G1 decides on m1 (all GOOD: M); G2 on m3..m5 (17 of 20: E); G3 on m7..m9 (4 of 12: N)."""
    text = []
    hits = []

    def route_notes(start_m, kind):
        n = {"N": 2, "E": 4, "M": 8}[kind]
        out = []
        for m in (start_m, start_m + 1):
            for i in range(n):
                out.append(((m) * MEASURE + MEASURE * i / n, "1"))
        return out

    def play(notes, plan):
        for i, (t, ch) in enumerate(notes):
            e = plan.get(i, 0.0)
            if e is not None:
                hits.append((t, "don", e))

    def group():
        s = "#SECTION\n#BRANCHSTART p,70,90\n"
        for r, pat in (("N", "1010,"), ("E", "1111,"), ("M", "11111111,")):
            s += "#%s\n%s\n%s\n" % (r, pat, pat)
        return s + "#BRANCHEND\n"

    text.append("1111,\n1111,\n")
    text.append(group())
    text.append("1111,\n1111,\n")
    text.append(group())
    text.append("1111,\n1111,\n")
    text.append(group())
    text.append("1111,\n")
    # m1, m2 on time
    play([(i * 0.5, "1") for i in range(8)], {})
    m_notes = route_notes(2, "M")
    # G2's section [4, 10): the 16 M notes and the 4 of m5 (8..9.5): 2 OK, 2 missed: 17 of 20 -> E
    plan = {3: 0.05, 9: -0.05, 10: None, 17: None}
    play(m_notes + [(4 * MEASURE + i * 0.5, "1") for i in range(4)], plan)
    # m6 (10..12): on time
    play([(5 * MEASURE + i * 0.5, "1") for i in range(4)], {})
    # G2 E route: measures 6,7 (12..16) 8 notes; m8 (16..) 4 notes; G3 section [12, 18): 12 notes, 4 GOOD
    e_notes = route_notes(6, "E")
    sec = e_notes + [(8 * MEASURE + i * 0.5, "1") for i in range(4)]
    play(sec, {i: None for i in (4, 5, 6, 7, 8, 9, 10, 11)})
    # m9 (18..20): on time
    play([(9 * MEASURE + i * 0.5, "1") for i in range(4)], {})
    # G3 N route: measures 10,11 (20..24): 4 notes; m12 (24..26): 4 notes
    play(route_notes(10, "N"), {})
    play([(12 * MEASURE + i * 0.5, "1") for i in range(4)], {})
    return "".join(text), hits


def branch_r():
    """m1 roll | m2 | G1 | m4 m5 | G2 | m7 m8 | G3 | m10; r,10,25; routes: N a note, E a roll, M a big roll.
    G1 decides on m1's roll (30 hits: M), G2 on G1's big roll (15: E), G3 on G2's roll (3: N)."""
    text = "5008,\n1000,\n"
    for _ in range(3):
        text += "#SECTION\n#BRANCHSTART r,10,25\n#N\n1000,\n#E\n5008,\n#M\n6008,\n#BRANCHEND\n"
        if _ == 0:
            text += "1000,\n1000,\n"
        elif _ == 1:
            text += "1000,\n1000,\n"
        else:
            text += "1000,\n"
    presses = []
    # m1 roll 0..1.5: 30 hits
    for k in range(30):
        presses.append((0.05 + 0.045 * k, "don" if k % 2 == 0 else "ka", 0.0, "RL"[k % 2]))
    presses.append((2.0, "don", 0.0, "R"))  # m2's note
    # G1 (t 4..6): M big roll 4.0..5.5: 15 hits
    for k in range(15):
        presses.append((4.05 + 0.09 * k, "don", 0.0, "RL"[k % 2]))
    presses.append((6.0, "don", 0.0, "R"))  # m4
    presses.append((8.0, "don", 0.0, "R"))  # m5
    # G2 (t 10..12): E roll 10.0..11.5: 3 hits
    for k in range(3):
        presses.append((10.2 + 0.3 * k, "don", 0.0, "RL"[k % 2]))
    presses.append((12.0, "don", 0.0, "R"))  # m7
    presses.append((14.0, "don", 0.0, "R"))  # m8
    # G3 (t 16..18): N note
    presses.append((16.0, "don", 0.0, "R"))
    presses.append((18.0, "don", 0.0, "R"))  # m10
    return text, presses


if __name__ == "__main__":
    main()
