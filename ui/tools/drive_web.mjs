// Runs a page of ui/tools/build_web.py's in headless Chrome, with real input, and takes pictures of it:
//
//   node ui/tools/drive_web.mjs DIR [--size WxH] [--scale S] [--arg ARG]... [--put FROM,TO]... [STEP]...
//
// DIR is build_web.py's OUT, and each ARG one of the program's; a file FROM is there as TO before the
// program starts (TO alone, ending in /: an empty folder). The steps, in order: `shot=PATH` a picture;
// `move=X,Y`, `click=X,Y`, `down=X,Y`, `up=X,Y`, `wheel=X,Y,DY` in the page's own pixels; `type=TEXT`;
// `key=NAME` (Enter, ArrowDown, Control+a); `size=WxH`; `wait=MS`; `fits` that it draws at the page's own pixels; `dark` and `light` the system's theme;
// `file=FROM,TO` a file of the program's file system copied out, `files=FOLDER,TO` a folder's; `frames=MS` how many frames it drew
// meanwhile; `drag=X,Y,MS` the same with the pointer dragged about; `ask=EXPRESSION` what the page answers, `until=EXPRESSION` waits for it to be so;
// `downloads=FOLDER` where files it is given go, `choose=PATH` what its file picker is answered with from
// here on, `drop=X,Y,PATH` a file dropped; `kept` until the browser has put the files away, `go=ARGS` another visit; `end` waits for the program to end. It prints the page's console and exits 1 on an error in it. $CHROME names Chrome.
import { spawn } from "node:child_process";
import { createServer } from "node:http";
import { mkdtempSync, readFileSync, rmSync, writeFileSync, existsSync } from "node:fs";
import { tmpdir } from "node:os";
import { extname, join, normalize, resolve } from "node:path";

const args = process.argv.slice(2);
const dir = args.shift();
let [width, height, scale] = [1040, 720, 1];
const programArgs = [], puts = [], steps = [];
while (args.length) {
  const a = args.shift();
  if (a === "--size") [width, height] = args.shift().split("x").map(Number);
  else if (a === "--scale") scale = Number(args.shift());
  else if (a === "--arg") programArgs.push(args.shift());
  else if (a === "--put") puts.push(args.shift());
  else steps.push(a);
}
const KINDS = { ".html": "text/html", ".js": "text/javascript", ".wasm": "application/wasm" };
let missing;
const server = createServer((ask, answer) => {
  const path = join(dir, normalize(decodeURIComponent(ask.url.split("?")[0])).replace(/[\\/]$/, "/index.html"));
  if (!existsSync(path)) { if (extname(path) === ".js" || extname(path) === ".html") missing = path; return answer.writeHead(404).end(); }
  answer.writeHead(200, { "content-type": KINDS[extname(path)] ?? "application/octet-stream" }).end(readFileSync(path));
});
await new Promise((r) => server.listen(0, "127.0.0.1", r));

const chrome = process.env.CHROME ?? ["C:/Program Files/Google/Chrome/Application/chrome.exe", "/usr/bin/google-chrome", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"].find(existsSync);
const profile = mkdtempSync(join(tmpdir(), "drive-web-"));
const browser = spawn(chrome, ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${profile}`, "--no-first-run", "--hide-scrollbars", "about:blank"], { stdio: ["ignore", "ignore", "pipe"] });
const base = await new Promise((r) => { let s = ""; browser.stderr.on("data", (d) => { s += d; const m = /ws:\/\/([^/]+)\//.exec(s); if (m) r(m[1]); }); });
const target = (await (await fetch(`http://${base}/json/list`)).json()).find((t) => t.type === "page");
const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((r) => { ws.onopen = r; });
let next = 0, bad = false, chosen;
const waiting = new Map();
ws.onmessage = ({ data }) => {
  const m = JSON.parse(data);
  if (m.id) { waiting.get(m.id)(m); waiting.delete(m.id); }
  else if (m.method === "Runtime.consoleAPICalled") {
    if (m.params.type === "error") bad = true;
    console.log(`[${m.params.type}]`, ...m.params.args.map((a) => a.value ?? a.description));
  } else if (m.method === "Page.fileChooserOpened") { console.log("drive_web: the browser's file picker opened"); call("DOM.setFileInputFiles", { files: [chosen], backendNodeId: m.params.backendNodeId }); }
  else if (m.method === "Page.javascriptDialogOpening") { console.log(`drive_web: the browser asked (${m.params.type})`); call("Page.handleJavaScriptDialog", { accept: true }); }
  else if (m.method === "Runtime.exceptionThrown") { bad = true; console.log("[exception]", m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.text); }
  else if (m.method === "Log.entryAdded" && !m.params.entry.url?.endsWith("favicon.ico") && !m.params.entry.text.startsWith("Blocked attempt to show a 'beforeunload'")) { if (m.params.entry.level === "error") bad = true; console.log(`[log ${m.params.entry.level}]`, m.params.entry.text); }
};
const call = (method, params = {}) => new Promise((resolve, reject) => {
  waiting.set(++next, (m) => (m.error ? reject(new Error(`${method}: ${m.error.message}`)) : resolve(m.result)));
  ws.send(JSON.stringify({ id: next, method, params }));
});
// A program over ui/web/events.ctx asks for the browser's next frame once for each it draws.
const count = () => ask("if (!window.drawn) { window.drawn = []; const own = window.requestAnimationFrame; window.requestAnimationFrame = (f) => { drawn.push(performance.now()); return own.call(window, f); }; } drawn.length = 0");
const tell = async (ms) => {
  const [n, longest] = await ask("[drawn.length, Math.max(0, ...drawn.slice(1).map((t, i) => t - drawn[i]))]");
  console.log(`drive_web: ${n} frames in ${ms} ms${n > 1 ? `, the longest wait between two ${longest.toFixed(0)} ms` : ""}`);
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const ask = async (expression) => {
  const r = await call("Runtime.evaluate", { expression, returnByValue: true, awaitPromise: true });
  if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description ?? r.exceptionDetails.text);
  return r.result.value;
};
const until = async (expression, ms, what) => { for (const end = Date.now() + ms; !(await ask(expression)); await sleep(50)) if (missing) throw new Error(`there is no ${missing}`); else if (Date.now() > end) throw new Error(`${what} took over ${ms} ms`); };
const resize = () => call("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: scale, mobile: false });
const mouse = (type, x, y, more = {}) => call("Input.dispatchMouseEvent", { type, x, y, button: type === "mouseMoved" || type === "mouseWheel" ? "none" : "left", clickCount: 1, ...more });
const CODES = { Enter: 13, Tab: 9, Escape: 27, Backspace: 8, Delete: 46, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, Home: 36, End: 35, PageUp: 33, PageDown: 34 };
const press = async (name) => {
  const parts = name.split("+"), key = parts.pop();
  const modifiers = parts.reduce((n, p) => n | { Alt: 1, Control: 2, Shift: 8 }[p], 0);
  const letter = /^[a-z]$/.test(key), digit = /^[0-9]$/.test(key);
  const e = { key, code: letter ? `Key${key.toUpperCase()}` : digit ? `Digit${key}` : key, windowsVirtualKeyCode: letter || digit ? key.toUpperCase().charCodeAt(0) : CODES[key], modifiers };
  // SDL follows the modifiers' own keys, so they are pressed too.
  const held = parts.map((p) => ({ key: p, code: `${p}Left`, windowsVirtualKeyCode: { Alt: 18, Control: 17, Shift: 16 }[p] }));
  for (const k of held) await call("Input.dispatchKeyEvent", { type: "rawKeyDown", modifiers, ...k });
  await call("Input.dispatchKeyEvent", { type: "rawKeyDown", ...e });
  await call("Input.dispatchKeyEvent", { type: "keyUp", ...e });
  for (const k of held.reverse()) await call("Input.dispatchKeyEvent", { type: "keyUp", ...k });
};

try {
  await Promise.all([call("Runtime.enable"), call("Log.enable"), call("Page.enable"), resize()]);
  await call("Browser.grantPermissions", { permissions: ["clipboardReadWrite", "clipboardSanitizedWrite"] }).catch(() => {});
  const files = puts.map((p) => p.endsWith("/") ? { to: p } : { to: p.split(",")[1], data: readFileSync(p.split(",")[0]).toString("base64") });
  const { identifier: putting } = await call("Page.addScriptToEvaluateOnNewDocument", { source: `window.uiWebPreRun = [() => {
    for (const f of ${JSON.stringify(files)}) {
      Module.FS.mkdirTree(f.to.slice(0, f.to.lastIndexOf("/")) || "/");
      if (f.data !== undefined) Module.FS.writeFile(f.to, Uint8Array.from(atob(f.data), (c) => c.charCodeAt(0)));
    }
  }];` });
  const query = programArgs.map((a) => `arg=${encodeURIComponent(a)}`).join("&");
  const load = async (query) => {
    const began = Date.now();
    await ask("window.isOld = true");
    await call("Page.navigate", { url: `http://127.0.0.1:${server.address().port}/?${query}` });
    await until("!window.isOld && typeof Module !== 'undefined' && (Module.calledRun || Module.exited !== undefined)", 30000, "loading");
    console.log(`drive_web: loaded in ${Date.now() - began} ms`);
  };
  await load(query);
  await sleep(500);
  for (const step of steps) {
    const at = step.indexOf("="), name = at < 0 ? step : step.slice(0, at), value = at < 0 ? "" : step.slice(at + 1);
    const [x, y, z] = value.split(",").map(Number);
    if (name === "shot") writeFileSync(value, Buffer.from((await call("Page.captureScreenshot", { format: "png" })).data, "base64"));
    else if (name === "move") await mouse("mouseMoved", x, y);
    else if (name === "down") { await mouse("mouseMoved", x, y); await mouse("mousePressed", x, y); }
    else if (name === "up") { await mouse("mouseMoved", x, y); await mouse("mouseReleased", x, y); }
    else if (name === "click") { await mouse("mouseMoved", x, y); await sleep(50); await mouse("mousePressed", x, y); await sleep(50); await mouse("mouseReleased", x, y); }
    else if (name === "wheel") { await mouse("mouseMoved", x, y); await sleep(50); await mouse("mouseWheel", x, y, { deltaX: 0, deltaY: z }); }
    else if (name === "type") for (const text of value) { await call("Input.dispatchKeyEvent", { type: "keyDown", text, key: text }); await call("Input.dispatchKeyEvent", { type: "keyUp", key: text }); }
    else if (name === "key") await press(value);
    else if (name === "size") { [width, height] = value.split("x").map(Number); await resize(); }
    else if (name === "wait") { await sleep(Number(value)); continue; }
    else if (name === "fits") {
      const [w, h] = await ask("[Module.canvas.width, Module.canvas.height]");
      if (Math.abs(w - width * scale) >= 1 || Math.abs(h - height * scale) >= 1) throw new Error(`the canvas is ${w}x${h} pixels in a page of ${width * scale}x${height * scale}`);
    }
    else if (name === "dark" || name === "light") await call("Emulation.setEmulatedMedia", { features: [{ name: "prefers-color-scheme", value: name }] });
    else if (name === "file") { const [from, to] = value.split(","); writeFileSync(to, Buffer.from(await ask(`btoa(Array.from(Module.FS.readFile(${JSON.stringify(from)}), (b) => String.fromCharCode(b)).join(""))`), "base64")); }
    // Another visit, with these arguments, a space between: what the browser keeps is there.
    else if (name === "go") { files.length = 0; await call("Page.removeScriptToEvaluateOnNewDocument", { identifier: putting }).catch(() => {}); await load(value.split(" ").filter(Boolean).map((a) => `arg=${encodeURIComponent(a)}`).join("&")); }
    else if (name === "downloads") await call("Browser.setDownloadBehavior", { behavior: "allow", downloadPath: resolve(value) });
    else if (name === "choose") { chosen = resolve(value); await call("Page.setInterceptFileChooserDialog", { enabled: true }); }
    else if (name === "drop") {
      const [, , ...path] = value.split(",");
      const data = { items: [], files: [resolve(path.join(","))], dragOperationsMask: 1 };
      for (const type of ["dragEnter", "dragOver", "drop"]) await call("Input.dispatchDragEvent", { type, x, y, data });
    }
    else if (name === "kept") await until("!Module.uiWeb.kept?.idbPersistState", 10000, "keeping files");
    else if (name === "until") await until(value, 30000, value);
    else if (name === "ask") console.log(`drive_web: ${value}: ${JSON.stringify(await ask(value))}`);
    else if (name === "files") {
      const [from, to] = value.split(",");
      for (const f of await ask(`Module.FS.readdir(${JSON.stringify(from)}).filter((f) => Module.FS.isFile(Module.FS.stat(${JSON.stringify(from)} + "/" + f).mode))`))
        writeFileSync(join(to, f), Buffer.from(await ask(`btoa(Array.from(Module.FS.readFile(${JSON.stringify(from)} + "/" + ${JSON.stringify(f)}), (b) => String.fromCharCode(b)).join(""))`), "base64"));
    }
    else if (name === "frames") {
      await count();
      await sleep(Number(value));
      await tell(value);
    } else if (name === "drag") {
      // Round and round from X,Y with the button down, as fast as the page takes it.
      await mouse("mouseMoved", x, y);
      await mouse("mousePressed", x, y);
      await count();
      for (const start = Date.now(); Date.now() - start < z; ) {
        const turn = (Date.now() - start) / 400;
        await mouse("mouseMoved", x + 90 * Math.sin(turn), y + 40 * Math.sin(turn / 2), { button: "left", buttons: 1 });
      }
      await tell(z);
      await mouse("mouseReleased", x, y);
    } else if (name === "end") { await until("Module.exited !== undefined", 30000, "the program's end"); console.log(`drive_web: it ended with ${await ask("Module.exited")}`); }
    else throw new Error(`no step ${step}`);
    await sleep(150);
  }
} catch (e) { bad = true; console.log("drive_web:", e.message); }
await call("Browser.close").catch(() => {});
await new Promise((r) => (browser.exitCode === null ? browser.once("exit", r) : r()));
server.close();
rmSync(profile, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 });
process.exit(bad ? 1 : 0);
