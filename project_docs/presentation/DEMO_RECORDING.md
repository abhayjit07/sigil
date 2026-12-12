# Recording the demo yourselves

This replaces the rendered `demo/demo.mp4`, which was deleted in `20aa163`. The demo program
(`experiments/demo/`) is unchanged. Every command below was dry-run on 2026-12-11 (Apple M4, jac 0.37.25),
except `live`, which makes real Claude calls.

The demo fills slide 8: Vinay, 4:50 to 8:55. That leaves about **3:50 of video** after 15 s on the slide.

| # | Scene | Command | Run time | Shows |
|---|---|---|---|---|
| 0 | setup | `demo setup` | 16 s | off camera: compiles the 6 versions |
| 1 | analyze | `demo analyze` | 22 s | effects read from the code; 1 group vs 5 groups |
| 2 | race | `demo race` | 45 s | data only loses log entries; ours 10 of 10 |
| 3 | speed | `demo speed` | 27 s | recorded answers: 17.6 s vs 6.5 s |
| 4 | names | `demo names` | 23 s | the runtime check: different files run together, same file in order |
| 5 | live | `demo live` | about 30 s | real Claude Sonnet, 6 calls |

Dry-run results (2026-12-11): analysis 3.16 ms; race 7 of 10 vs 10 of 10 (run 1 lost `rows`);
speed 2.72x, identical `review.md`; names run 1 parallel (about 1.2 s), run 2 kept in order (about 2.1 s).

## 1. Prepare the machine (once, about 10 minutes)

1. Use a terminal with 24-bit colour on a **dark** background (iTerm2, Ghostty, or macOS Terminal).
   The demo's colours are made for dark backgrounds.
2. Make the window at least **84 columns x 25 rows**. Raise the font size until the window fills most
   of the screen at that size (about 20 to 24 pt on a 1080p display).
3. Turn on Do Not Disturb, hide the Dock and menu-bar clutter, and close other windows.
4. Open the terminal at the repo and set up a clean prompt and a short command:

   ```bash
   cd "$HOME/Library/Mobile Documents/com~apple~CloudDocs/U-M/U-M Courses/AC/sigil"
   PROMPT='%F{245}$%f '
   demo() { /usr/bin/python3 experiments/demo/demo.py "$@"; }
   ```

   **Use `/usr/bin/python3`, not `python3`.** The pyenv Python 3.13.5 on Vinay's machine lacks blake2,
   so `import hashlib` prints a red `ValueError: unsupported hash type blake2s` traceback at the top of
   the analyze and names scenes. It is harmless but appears on screen. macOS's Python 3.9 does not have this problem.

5. Check the toolchain: `jac --version` must print `0.37.25`.
6. For scene 5, check that Claude Code is logged in: `claude -p "Reply with ok"` should print `ok`.
   Scene 5 uses the Claude Code subscription (the `claude-cc` adapter), not an API key.

## 2. Compile and rehearse (off camera, about 5 minutes)

```bash
export DEMO_RESULTS="$PWD/experiments/demo/takes_$(date +%Y%m%d).jsonl"
demo setup        # all six lines must end in "ok"
```

Run each scene once to rehearse the narration. No `clear` is needed: since 2026-12-11 no scene clears or overwrites earlier output. Leave `live` out of the
rehearsal to save calls, or run it once to check the login. `DEMO_RESULTS` saves every scene's numbers,
one JSON line each, for the project log.

## 3. Record: one continuous take, no editing

The narration, scene by scene and tied to what appears on screen, is in `DEMO_SPEAKER_NOTES.md`.

1. Do one full dress rehearsal from start to finish, with the timer on your phone. Leave `live` in if
   you can spare 6 calls, so that you know how long it really takes.
2. Run `demo setup` again just before the take, and check that all six lines say `ok`.
3. Set `export DEMO_RESULTS="$PWD/experiments/demo/takes_$(date +%Y%m%d).jsonl"`. This saves the take's numbers for the log.
4. Start the scene loop. Each **Enter** starts the next scene, below the previous one (nothing is cleared):

   ```bash
   for s in analyze race speed names live; do read -s; demo $s; done
   ```

5. Start recording the terminal window **with the microphone on** (Cmd+Shift+5, Record Selected Window,
   Options: your microphone). Use a headset mic if you have one, and keep the room quiet.
6. Say the opening on the blank screen, then press Enter for each scene once the previous one has
   finished and you have said its last line.
7. After scene 5's result, say the wrap-up line and stop recording.

Things that can go wrong, and what to do on camera:
- **The race shows no wrong run** ("no lost entry this time"): say the fallback line in the notes and keep going.
- **The live scene errors** (network or login): say the fallback line and go to the wrap-up.
- **Any other scene exits with an error:** stop and start the take again. It means something wasn't set up, so run `demo setup` again first.

Expected length: about 3:20 to 3:40. The programs take about 2:30 of it, and none of it can be sped up.

## 4. After the take

1. Watch it through once. Check that the text is readable and the voice is clear.
2. Put the video on slide 8 (or play it from slide 8).
3. Update the demo table in `script.md`: it still points at the deleted `demo/demo.mp4` and `demo.srt`.
4. Add an entry to `PROJECT_LOG.md` with the numbers from `$DEMO_RESULTS`, and say that it was one
   unedited take.
