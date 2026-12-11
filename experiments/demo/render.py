#!/usr/bin/env python3
"""Edit the recorded takes and the demo slides into the finished demo video.

    python3 experiments/demo/render.py            # project_docs/presentation/demo/demo.mp4
    python3 experiments/demo/render.py --still 95 # one frame, as still.png, to check a moment

Needs ffmpeg, pdftoppm, and the Python packages pillow and pyte. Reads takes/ (record.py's
output), demo_slides.pdf (title bars, empty terminals, sidebars, in-between slides) and
source/ids.json (which slide is which). Writes demo.mp4 (silent, for the speaker to narrate
over), demo.srt (the narration, timed) and source/timeline.json (read by mkscript.js).

Nothing on the terminal is typed in by hand: it is each program's real output, replayed
through a terminal emulator at the recorded times. EDIT below is the full list of cuts,
pauses and speed changes."""
import argparse, json, os, subprocess, tempfile
import pyte
from PIL import Image, ImageDraw, ImageFont

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PRES = os.path.join(REPO, "project_docs", "presentation"); DEMO = os.path.join(PRES, "demo")
FPS, FADE, TYPE = 30, 0.3, 1.2                       # frames/s, crossfade s, time to type the command
INK, GREY, BLUE, RED = "#1C2230", "#8A93A6", "#80B1E6", "#FF7B72"

# ("slide", id, seconds) or ("take", scene, [segments]); a segment is (from, to, speed) in the
# take's own seconds, or a number: hold the current picture that long.
EDIT = [
    ("slide", "setup", 12),
    ("slide", "card1", 6), ("take", "analyze", [(0, 22.03, 1), 4]), ("slide", "result1", 7),
    ("slide", "card2", 6), ("take", "race", [(0, 3.6, 1), (3.6, 37.07, 2), 6, (43.05, 44.31, 1), 7.5]), ("slide", "result2", 7),
    ("slide", "card3", 6), ("take", "speed", [(0, 0.05, 1), 1, (6.58, 25.98, 1), 6]), ("slide", "result3", 7),
    ("slide", "card4", 6), ("take", "names", [(0, 0.05, 1), 2, (3.23, 3.25, 1), 3.5, (6.32, 7.34, 1), 4.5, (13.95, 13.98, 1), 4.5, (17.04, 19.08, 1), 5]), ("slide", "result4", 6),
    ("slide", "card5", 5), ("take", "live", [(0, 0.05, 1), 1, (5.13, 27.35, 1), 5]), ("slide", "result5", 7),
    ("slide", "recap", 8)]

# What the speaker says while each slide or sidebar is on screen.
SAY = {
    "setup": "Everything here really runs, on one laptop. We compare three versions: Sigil today, a version that looks only at data, and ours.",
    "card1": "First, what does the compiler see? This skill audits one data file.",
    "analyze:skill": "It has five steps. The first four each save a result in the same log file. The last one reads that log.",
    "analyze:effects": "Now the compiler reads each step's code. It finds that four of them read and write audit dot json.",
    "analyze:groups": "Looking only at data, all five would start at once.",
    "result1": "Ours sees the shared file, and keeps them in order. This took three milliseconds.",
    "card2": "So does that matter? We run both versions ten times.",
    "race:start": "Data only is on the left. Ours is on the right.",
    "race:firstloss": "The first run on the left is already wrong. Two steps read the log and both save, so the second save wipes out the first. Some runs even crash on a half-written log.",
    "race:tally": "The left got seven of ten right. Ours got all ten.",
    "race:logs": "Here is the log from run one. The row count is missing, and no error was shown.",
    "result2": "Three of ten runs went wrong, and only the timing was different.",
    "card3": "Now speed. This skill reviews one code change from three angles.",
    "speed:go": "The model's answers were recorded earlier, and play back at their real speed. Sigil today asks one question at a time. Ours asks all three at once, so it only waits for the slowest one.",
    "speed:done": "Sigil today needed seventeen seconds. Ours needed six.",
    "result3": "That is almost three times faster, and both saved reviews are identical.",
    "card4": "Next, what if two names are really one file?",
    "names:run1": "This small program was compiled once. In run one, the steps get two different files.",
    "names:check1": "The check says they are different, so they run together.",
    "names:run2": "In run two, both names lead to the same file.",
    "names:check2": "The check sees that, and keeps them in order. Nothing is lost.",
    "result4": "The same program made the right choice both times.",
    "card5": "Last, the same review with a live model.",
    "live:go": "This time, nothing is replayed. Claude Sonnet writes every answer while the program waits. First comes Sigil today, one question after another.",
    "live:go2": "Then ours, all three together.",
    "live:done": "Five seconds, instead of fifteen.",
    "result5": "This is one run, and live times vary. That is why we measured with recorded answers.",
    "recap": "So ours kept the result right, it was faster, and it checks the real files."}

font = lambda name, size: ImageFont.truetype(os.path.join(PRES, "fonts", name + ".ttf"), size)

class Take:
    """One take, fed to a terminal emulator; state(t) only ever moves forward."""
    def __init__(self, scene, ids):
        d = json.load(open(os.path.join(DEMO, "takes", scene + ".json"))); assert d["rc"] == 0, scene
        self.scene, self.ev, self.i = scene, d["events"], 0
        full = pyte.Screen(84, 25); st = pyte.Stream(full); cols = rows = 0
        for _, x in self.ev:
            st.feed(x); cols = max([cols] + [len(l.rstrip()) for l in full.display]); rows = max([rows] + [k + 1 for k, l in enumerate(full.display) if l.strip()])
        self.size = min(25, int(1105 / (max(cols, 70) * 0.6))); self.lh = min(int(self.size * 1.5), int(628 / rows)); self.gap = 50 + min(14, (628 - rows * self.lh) // 2)
        self.screen = pyte.Screen(84, 25); self.stream = pyte.Stream(self.screen); self.rows = rows
        self.cues = [(t, f"{scene}:{c}") for t, c in d["cues"] if f"{scene}:{c}" in ids]
        self.first = next(i for i in ids if i.startswith(scene + ":"))
        self.reg, self.bold, self.sign = font("JetBrainsMono-Regular", self.size), font("JetBrainsMono-Bold", self.size), font("Inter-Bold", self.size)
    def state(self, t):
        while self.i < len(self.ev) and self.ev[self.i][0] <= t: self.stream.feed(self.ev[self.i][1]); self.i += 1
        return ([self.first] + [i for a, i in self.cues if a <= t])[-1], tuple(self.screen.display)
    def draw(self, bg, box, typed, pill):
        im = bg.copy(); g = ImageDraw.Draw(im); x0, y0, w, h = box; cw = self.reg.getlength("0"); px, top = x0 + 22, y0 + 16
        # header line: the command that was run, and how fast this part plays
        f = font("JetBrainsMono-Bold", 22); g.text((px, top), "$", GREY, f); g.text((px + 2 * f.getlength("0"), top), typed, "#FFFFFF", f)
        if pill:
            p = font("Inter-Bold", 18); tw = p.getlength(pill[0]); r = (x0 + w - 22 - tw - 24, top - 2, x0 + w - 22, top + 28)
            g.rounded_rectangle(r, 8, outline=pill[1], width=2); g.text(((r[0] + r[2]) / 2, (r[1] + r[3]) / 2), pill[0], pill[1], p, anchor="mm")
        g.line((px, top + 42, x0 + w - 22, top + 42), "#3A4356", 1)
        for y in range(self.rows):
            row = self.screen.buffer[y]; x = 0; ty = top + self.gap + (y - 1) * self.lh + (self.lh - self.size * 1.3) / 2
            while x < 84:
                c = row[x]; n = x + 1
                while n < 84 and (row[n].fg, row[n].bold, row[n].data == "█") == (c.fg, c.bold, c.data == "█") and c.data not in "✓✗" and row[n].data not in "✓✗": n += 1
                s = "".join(row[k].data for k in range(x, n)); col = "#FFFFFF" if c.fg == "default" else "#" + c.fg
                if c.data == "█": g.rounded_rectangle((px + x * cw, ty + self.size * 0.12, px + n * cw, ty + self.size * 1.2), 4, col)
                elif c.data in "✓✗": g.text((px + (x + 0.5) * cw, ty + self.size * 0.66), c.data, col, self.sign, anchor="mm")
                elif s.strip(): g.text((px + x * cw, ty), s, col, self.bold if c.bold else self.reg)
                x = n
        return im

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--still", type=float, action="append"); ap.add_argument("--out", default=DEMO); a = ap.parse_args()
    meta = json.load(open(os.path.join(DEMO, "source", "ids.json"))); ids = meta["ids"]; box = [round(v * 144) for v in meta["term"]]
    tmp = tempfile.mkdtemp(); subprocess.run(["pdftoppm", "-scale-to-x", "1920", "-scale-to-y", "1080", "-png", os.path.join(DEMO, "demo_slides.pdf"), tmp + "/d"], check=True)
    files = sorted(os.listdir(tmp)); assert len(files) == len(ids), "slides and ids.json differ"
    bg = {i: Image.open(os.path.join(tmp, f)).convert("RGB") for i, f in zip(ids, files)}

    def frames():
        """(slide id, key, draw function) for every frame of the video"""
        for kind, name, spec in EDIT:
            if kind == "slide":
                for _ in range(round(spec * FPS)): yield name, name, lambda i=name: bg[i]
                continue
            tk = Take(name, ids); cmd = f"python3 demo.py {name}"; cur = None
            for k in range(round(TYPE * FPS)):
                s = cmd[:min(len(cmd), int(k / FPS / (TYPE * 0.75) * len(cmd)) + 1)]
                yield tk.first, (name, s), lambda s=s: tk.draw(bg[tk.first], box, s, None)
            live = ("LIVE", RED) if name == "live" else None
            for seg in spec:
                hold = not isinstance(seg, tuple); t0, t1, v = (0, seg, 1) if hold else seg
                pill = live or (("2× speed", BLUE) if v == 2 else None)
                for k in range(max(1, round((t1 - t0) / v * FPS))):
                    if not hold: cur = tk.state(t0 + (k + 1) / FPS * v if t0 + (k + 1) / FPS * v < t1 else t1)
                    i, scr = cur; yield i, (i, scr, pill), lambda i=i, p=pill: tk.draw(bg[i], box, cmd, p)

    out = None
    if not a.still:
        mp4 = os.path.join(a.out, "demo.mp4")
        out = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "1920x1080", "-r", str(FPS), "-i", "-", "-vf", "scale=out_color_matrix=bt709:out_range=tv", "-c:v", "libx264", "-preset", "medium",
                                "-crf", "16", "-tune", "animation", "-pix_fmt", "yuv420p", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-movflags", "+faststart", mp4], stdin=subprocess.PIPE)
    n, last_id, last_key, im, old, fade, marks = 0, None, None, None, None, 0, []
    want = {round(s * FPS) for s in a.still or []}
    for i, key, draw in frames():
        if i != last_id: marks.append([i, n / FPS]); old, fade, last_id = im, round(FADE * FPS) if im else 0, i
        if key != last_key: im, last_key, raw = draw(), key, None
        pic = im
        if fade: pic = Image.blend(im, old, fade / (round(FADE * FPS) + 1)); fade -= 1
        if n in want: pic.save(os.path.join(a.out, f"still_{n/FPS:06.1f}.png"))
        if out:
            if pic is im: raw = raw or im.tobytes(); out.stdin.write(raw)
            else: out.stdin.write(pic.tobytes())
        n += 1
    if not out: return
    out.stdin.close(); assert out.wait() == 0
    total = n / FPS; ends = [m[1] for m in marks[1:]] + [total]
    stamp = lambda t: f"{int(t//3600):02}:{int(t%3600//60):02}:{int(t%60):02},{int(t%1*1000):03}"
    srt, tl = [], []
    for (i, t), e in zip(marks, ends):
        tl.append({"id": i, "start": round(t, 2), "end": round(e, 2), "say": SAY[i]}); words = len(SAY[i].split()); t += 0.3
        rate = max(2.3, words / (e - t - 0.2))          # words a second: relaxed, or whatever the slot allows
        if rate > 2.7: print(f"tight: {i} {rate:.2f} words/s")
        for s in SAY[i].replace("? ", "?|").replace(". ", ".|").split("|"):
            d = len(s.split()) / rate; srt.append(f"{len(srt)+1}\n{stamp(t)} --> {stamp(t+d)}\n{s}\n"); t += d
    open(os.path.join(a.out, "demo.srt"), "w").write("\n".join(srt)); json.dump(tl, open(os.path.join(DEMO, "source", "timeline.json"), "w"), indent=1)
    print(f"{total:.1f} s, {n} frames, {sum(len(s.split()) for s in SAY.values())} words, {os.path.getsize(mp4)/1e6:.1f} MB")

if __name__ == "__main__": main()
