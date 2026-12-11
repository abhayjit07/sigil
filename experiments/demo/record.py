#!/usr/bin/env python3
"""Run one demo scene in an isolated 84x25 terminal and save its output with timestamps.

    python3 experiments/demo/record.py <scene> <out.json>

The take is {"events": [[seconds, text], ...], "cues": [[seconds, name], ...]}: what the
program really printed, and when. render.py turns takes into video."""
import fcntl, json, os, pty, re, struct, subprocess, sys, termios, time
scene, dst = sys.argv[1:3]
here = os.path.dirname(os.path.abspath(__file__))
m, s = pty.openpty(); fcntl.ioctl(s, termios.TIOCSWINSZ, struct.pack("HHHH", 25, 84, 0, 0))
t0 = time.time()
p = subprocess.Popen([sys.executable, os.path.join(here, "demo.py"), scene], stdin=s, stdout=s, stderr=s, env=dict(os.environ, TERM="xterm-256color"), close_fds=True)
os.close(s); buf, ev, cues = b"", [], []
while True:
    try: d = os.read(m, 65536)
    except OSError: break
    if not d: break
    t = time.time() - t0; buf += d
    cut = buf.rfind(b"\x1b]777;"); end = len(buf) if cut < 0 or b"\x07" in buf[cut:] else cut   # keep a split marker whole
    txt, buf = buf[:end].decode("utf-8", "ignore"), buf[end:]
    cues += [[t, c] for c in re.findall(r"\x1b\]777;(\w+)\x07", txt)]
    ev.append([t, re.sub(r"\x1b\]777;\w+\x07", "", txt)])
rc = p.wait(); json.dump({"scene": scene, "rc": rc, "secs": time.time() - t0, "events": ev, "cues": cues}, open(dst, "w"))
print(scene, "exit", rc, f"{time.time()-t0:.1f}s", cues)
