// Opens the exported game in a headless Chrome and gets into a match against bots, the way
// a player would: Enter on PLAY in the main menu, and Enter again on the Play screen.
//
//   node tests/web/play_check.js             serves export/web by itself and plays that
//   node tests/web/play_check.js ADDRESS     plays the game at an address, for instance
//                                            http://localhost:8080 after ./deploy.sh
//
// The game draws itself on one canvas, so nothing on it can be read. What can be asked is
// what the page says is true (paintballPage.keys() in tools/web_shell.html), and the word
// "match" is in there while a match is on. Exits 1 if that word never comes, or if the
// browser or the game reported an error. A picture of the match goes to .shots/web/.
//
// Needs Node 22 or newer and Chrome or Chromium. CHROME=/path/to/chrome says where it is, if
// it isn't found. It draws in software, the same on every machine. BROWSER_GPU=1 draws on
// the graphics card, which is quicker.
"use strict";
const fs = require("fs");
const http = require("http");
const os = require("os");
const path = require("path");
const { spawn, spawnSync } = require("child_process");

const ROOT = path.join(__dirname, "..", "..");
const SITE = path.join(ROOT, "export", "web");
const PICTURE = path.join(ROOT, ".shots", "web", "match.png");
const BROWSERS = ["google-chrome-stable", "google-chrome", "chromium", "chromium-browser"];
const TYPES = { ".html": "text/html", ".js": "text/javascript", ".wasm": "application/wasm", ".png": "image/png" };
const DRAWN_BY = process.env.BROWSER_GPU === "1" ? ["--use-angle=gl"] : ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"];
// Drawing in software on a small machine is slow, so everything gets a lot of time.
const LOAD_SECONDS = 180;
const MATCH_SECONDS = 180;
const BETWEEN_PRESSES = 5;
const PLAY_SECONDS = 25;
const ALL_SECONDS = 480;

const LOADED = "document.getElementById('canvas') !== null && document.getElementById('status') === null";
const IN_MATCH = "window.paintballPage.keys().split(' ').includes('match')";

const sleep = (seconds) => new Promise((resolve) => setTimeout(resolve, seconds * 1000));

// Hands out the exported files the plainest way there is, with no special headers: any web
// server has to do.
function serveExport() {
  if (!fs.existsSync(path.join(SITE, "index.html"))) {
    throw new Error("there is no game in export/web. Export it first (docs/hosting.md).");
  }
  const server = http.createServer((request, answer) => {
    const name = path.basename(new URL(request.url, "http://localhost").pathname) || "index.html";
    const file = path.join(SITE, name);
    if (!fs.existsSync(file)) return answer.writeHead(404).end();
    answer.writeHead(200, { "Content-Type": TYPES[path.extname(name)] || "application/octet-stream" });
    return fs.createReadStream(file).pipe(answer);
  });
  return new Promise((resolve) => {
    server.listen(0, "127.0.0.1", () => resolve({ server, address: `http://127.0.0.1:${server.address().port}/` }));
  });
}

function findBrowser() {
  if (process.env.CHROME) return process.env.CHROME;
  const found = BROWSERS.find((name) => spawnSync("sh", ["-c", `command -v ${name}`]).status === 0);
  if (!found) throw new Error("no Chrome or Chromium was found. Say where it is: CHROME=/path/to/chrome");
  return found;
}

// Starts a browser with a new profile. Answers it and the port it can be driven on.
function launch(profile) {
  const args = ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${profile}`, "--no-first-run", "--no-default-browser-check",
    "--window-size=1280,720", "--mute-audio", ...DRAWN_BY, "--ignore-gpu-blocklist", "--disable-component-update", "about:blank"];
  const browser = spawn(findBrowser(), args, { stdio: ["ignore", "ignore", "pipe"] });
  return new Promise((resolve, reject) => {
    let said = "";
    browser.once("error", reject);
    browser.once("exit", () => reject(new Error(`the browser stopped: ${said.slice(-400)}`)));
    browser.stderr.on("data", (chunk) => {
      said += chunk;
      const found = /DevTools listening on ws:\/\/127\.0\.0\.1:(\d+)\//.exec(said);
      if (found) resolve({ browser, port: Number(found[1]) });
    });
  });
}

// The browser's one tab. ask() gives it a command of the browser's debugging protocol, and
// what it or the game complains about lands in problems.
async function openTab(port, problems) {
  const tabs = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  const socket = new WebSocket(tabs.find((tab) => tab.type === "page").webSocketDebuggerUrl);
  await new Promise((resolve, reject) => { socket.onopen = resolve; socket.onerror = reject; });
  const waiting = new Map();
  socket.onmessage = ({ data }) => {
    const message = JSON.parse(data);
    const problem = problemIn(message);
    if (problem) problems.push(problem.slice(0, 400));
    if (!waiting.has(message.id)) return;
    const { resolve, reject } = waiting.get(message.id);
    waiting.delete(message.id);
    if (message.error) reject(new Error(message.error.message));
    else resolve(message.result);
  };
  let last = 0;
  const ask = (method, params = {}) => new Promise((resolve, reject) => {
    last += 1;
    waiting.set(last, { resolve, reject });
    socket.send(JSON.stringify({ id: last, method, params }));
  });
  for (const part of ["Page", "Runtime", "Log", "Network"]) await ask(`${part}.enable`);
  // Only a page in front may have the mouse, and the game asks for it in a match.
  await ask("Page.bringToFront");
  return { ask, problems, close: () => socket.close() };
}

// The complaint in a message from the browser, or "". What the game reports with an error
// comes by as the page's own console.error.
function problemIn({ method, params }) {
  if (method === "Runtime.exceptionThrown") {
    const { exception, text } = params.exceptionDetails;
    return `page error: ${(exception && exception.description) || text}`;
  }
  if (method === "Runtime.consoleAPICalled" && params.type === "error") {
    return `console: ${params.args.map((arg) => arg.value || arg.description || "").join(" ")}`;
  }
  if (method === "Log.entryAdded" && params.entry.level === "error") {
    return `browser: ${params.entry.text} ${params.entry.url || ""}`;
  }
  return "";
}

async function isTrue(tab, js) {
  const { result } = await tab.ask("Runtime.evaluate", { expression: js });
  return result.value === true;
}

async function pressEnter(tab) {
  const key = { key: "Enter", code: "Enter", windowsVirtualKeyCode: 13, nativeVirtualKeyCode: 13 };
  await tab.ask("Input.dispatchKeyEvent", { type: "rawKeyDown", ...key });
  await sleep(0.1);
  await tab.ask("Input.dispatchKeyEvent", { type: "keyUp", ...key });
}

// Asks once a second, and presses Enter now and then if it should. Gives up early once
// something was reported.
async function waitFor(tab, js, seconds, pressing = false) {
  for (let second = 1; second <= seconds && tab.problems.length === 0; second++) {
    if (await isTrue(tab, js)) return true;
    if (pressing && second % BETWEEN_PRESSES === 0) await pressEnter(tab);
    await sleep(1);
  }
  return false;
}

async function play(tab, address) {
  await tab.ask("Page.navigate", { url: address });
  if (!(await waitFor(tab, LOADED, LOAD_SECONDS))) throw new Error("the game never finished loading");
  console.log("[web] the game loaded");
  if (!(await waitFor(tab, IN_MATCH, MATCH_SECONDS, true))) throw new Error("no match started");
  console.log("[web] a match is on");
  // A new player is first asked about fullscreen, and Enter says yes. In the match itself
  // Enter does nothing, so pressing it a few times too often is fine.
  for (let second = 0; second < PLAY_SECONDS; second += BETWEEN_PRESSES) {
    await sleep(BETWEEN_PRESSES);
    await pressEnter(tab);
  }
  const { data } = await tab.ask("Page.captureScreenshot", { format: "png" });
  fs.mkdirSync(path.dirname(PICTURE), { recursive: true });
  fs.writeFileSync(PICTURE, Buffer.from(data, "base64"));
  if (!(await isTrue(tab, IN_MATCH))) throw new Error("the match was over at once");
}

async function main() {
  const problems = [];
  const profile = fs.mkdtempSync(path.join(os.tmpdir(), "paintball-web-"));
  let served = null;
  let browser = null;
  const check = async () => {
    if (typeof WebSocket === "undefined") throw new Error("this check needs Node 22 or newer");
    if (!process.argv[2]) served = await serveExport();
    const started = await launch(profile);
    browser = started.browser;
    const tab = await openTab(started.port, problems);
    await play(tab, process.argv[2] || served.address);
    tab.close();
  };
  // A browser that hangs or goes away must not keep the check waiting for ever.
  const tooLong = sleep(ALL_SECONDS).then(() => { throw new Error("the browser stopped answering"); });
  try {
    await Promise.race([check(), tooLong]);
  } catch (error) {
    problems.unshift(error.message);
  }
  if (served) served.server.close();
  if (browser) {
    const gone = new Promise((resolve) => browser.once("close", resolve));
    browser.kill();
    await gone;
  }
  fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
  for (const problem of problems) console.log(`[web] ${problem}`);
  console.log(problems.length === 0 ? "[web] PASS" : "[web] FAILED");
  process.exit(problems.length === 0 ? 0 : 1);
}

main();
