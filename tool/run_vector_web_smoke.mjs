// Node 20: node --experimental-websocket tool/run_vector_web_smoke.mjs /path/to/sqlite3.wasm
// Node 22+: node tool/run_vector_web_smoke.mjs /path/to/sqlite3.wasm
// Run from the repository root. Set CHROME_EXECUTABLE outside macOS.
import { spawn, spawnSync } from 'node:child_process';
import { copyFileSync, existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';

const wasm = process.argv[2];
if (!wasm || !existsSync(wasm) || typeof WebSocket === 'undefined') {
  throw new Error('Supply a compatible sqlite3.wasm path and use Node 22+ or Node 20 --experimental-websocket.');
}
const directory = mkdtempSync(join(tmpdir(), 'sql-engine-vector-web-'));
const chromeExecutable = process.env.CHROME_EXECUTABLE ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
let chrome;
let socket;
let server;
const deadline = setTimeout(() => { console.error('Browser test timed out'); chrome?.kill(); process.exit(1); }, 45000);
try {
  copyFileSync(wasm, join(directory, 'sqlite3.wasm'));
  writeFileSync(join(directory, 'index.html'), '<!doctype html><pre id="result">RUNNING</pre><script>globalThis.report = message => document.getElementById("result").textContent = message;</script><script src="main.js"></script>');
  const build = spawnSync('dart', ['compile', 'js', 'tool/vector_web_smoke.dart', '-o', join(directory, 'main.js')], { encoding: 'utf8' });
  if (build.status !== 0) { throw new Error(build.stderr || build.stdout || 'Dart compilation failed'); }
  server = createServer((request, response) => {
    const name = new Map([['/', 'index.html'], ['/index.html', 'index.html'], ['/main.js', 'main.js'], ['/sqlite3.wasm', 'sqlite3.wasm']]).get(request.url);
    if (!name) { response.writeHead(404).end(); return; }
    const contentType = name.endsWith('.wasm') ? 'application/wasm' : name.endsWith('.js') ? 'application/javascript' : 'text/html';
    response.writeHead(200, { 'Content-Type': contentType }).end(readFileSync(join(directory, name)));
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const profile = join(directory, 'profile');
  chrome = spawn(chromeExecutable, ['--headless', '--disable-gpu', '--disable-extensions', '--no-first-run', '--remote-debugging-port=0', `--user-data-dir=${profile}`, 'about:blank'], { stdio: 'ignore' });
  chrome.on('error', error => { console.error(error.message); });
  const portFile = join(profile, 'DevToolsActivePort');
  for (let i = 0; i < 100 && !existsSync(portFile); i++) { await delay(100); }
  if (!existsSync(portFile)) { throw new Error('Chrome did not start; check CHROME_EXECUTABLE.'); }
  const port = readFileSync(portFile, 'utf8').split('\n')[0];
  const tabs = await (await fetch(`http://127.0.0.1:${port}/json`)).json();
  const tab = tabs.find(item => item.type === 'page');
  socket = new WebSocket(tab.webSocketDebuggerUrl);
  await new Promise((resolve, reject) => { socket.addEventListener('open', resolve, { once: true }); socket.addEventListener('error', reject, { once: true }); });
  let seq = 0;
  let onLoaded;
  const pending = new Map();
  socket.addEventListener('message', event => {
    const message = JSON.parse(event.data);
    if (message.id && pending.has(message.id)) {
      const { resolve, reject } = pending.get(message.id);
      pending.delete(message.id);
      message.error ? reject(new Error(message.error.message)) : resolve(message.result);
    }
    if (message.method === 'Page.loadEventFired') { onLoaded?.(); }
  });
  function send(method, params = {}) {
    return new Promise((resolve, reject) => {
      const id = ++seq;
      pending.set(id, { resolve, reject });
      socket.send(JSON.stringify({ id, method, params }));
    });
  }
  await send('Page.enable');
  const loaded = new Promise(resolve => { onLoaded = resolve; });
  await send('Page.navigate', { url: `http://127.0.0.1:${server.address().port}/index.html` });
  await loaded;
  const result = await send('Runtime.evaluate', {
    expression: `(async () => { for (let i = 0; i < 200; i++) { const text = document.getElementById('result')?.textContent; if (text && text !== 'RUNNING') return text; await new Promise(resolve => setTimeout(resolve, 100)); } return 'TIMEOUT'; })()`,
    awaitPromise: true, returnByValue: true,
  });
  const text = result.result.value;
  console.log(text);
  if (!text?.startsWith('PASS:')) { throw new Error('Browser persistence smoke test failed'); }
} finally {
  clearTimeout(deadline);
  socket?.close();
  if (chrome && chrome.exitCode === null) {
    const exited = new Promise(resolve => chrome.once('exit', resolve));
    chrome.kill();
    await exited;
  }
  if (server) { await new Promise(resolve => server.close(resolve)); }
  rmSync(directory, { recursive: true, force: true });
}
