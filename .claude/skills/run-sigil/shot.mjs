// Screenshot Observatory pages with headless Chromium (Playwright).
//
//   node .claude/skills/run-sigil/shot.mjs [route ...]
//     route: a hash route like "/", "/dashboard", "/library", "/settings/models"
//   env: SIGIL_OBS (default http://127.0.0.1:8199), SHOT_DIR (default $TMPDIR/sigil-shots),
//        PW_DIR (where `npm i playwright` was run; default ~/.cache/run-sigil)
//
// For each route: loads the page, waits for the app shell to paint, saves
// <SHOT_DIR>/<route>.png, and prints the page's visible text (first 600 chars)
// plus any console errors, so an agent can check the result without opening the PNG.
import { createRequire } from "node:module";
import { mkdirSync } from "node:fs";
import os from "node:os";
import path from "node:path";

const pwDir = process.env.PW_DIR || path.join(os.homedir(), ".cache", "run-sigil");
const require = createRequire(path.join(pwDir, "package.json"));
const { chromium } = require("playwright");

const base = process.env.SIGIL_OBS || "http://127.0.0.1:8199";
const outDir = process.env.SHOT_DIR || path.join(os.tmpdir(), "sigil-shots");
mkdirSync(outDir, { recursive: true });
const routes = process.argv.slice(2).length ? process.argv.slice(2) : ["/"];

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
const errors = [];
page.on("console", (m) => { if (m.type() === "error") errors.push(m.text()); });
page.on("pageerror", (e) => errors.push(String(e)));

for (const r of routes) {
  errors.length = 0;
  await page.goto(`${base}/#${r}`, { waitUntil: "networkidle", timeout: 60000 });
  // The app fetches its data after first paint; give the api_* calls a moment.
  await page.waitForTimeout(2500);
  const name = (r.replace(/[^a-z0-9]+/gi, "_").replace(/^_|_$/g, "") || "studio") + ".png";
  const file = path.join(outDir, name);
  await page.screenshot({ path: file, fullPage: false });
  const text = (await page.innerText("body")).replace(/\s+/g, " ").trim();
  console.log(`== ${r}  ->  ${file}`);
  console.log(text.slice(0, 600));
  if (errors.length) console.log("console errors:\n  " + errors.join("\n  "));
}
await browser.close();
