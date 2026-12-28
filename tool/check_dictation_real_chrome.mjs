import { spawn, execSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const fixtureWeb = process.argv[2];
if (!fixtureWeb) throw new Error('Expected disposable archive fixture Web output');

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const deadline = Date.now() + 120_000;
const dir = mkdtempSync(join(tmpdir(), 'studydeck-real-chrome-'));
const chromePath = execSync('command -v google-chrome || command -v chromium || command -v chromium-browser', {encoding: 'utf8'}).trim();
const server = spawn('python3', ['-m', 'http.server', '8123', '--bind', '127.0.0.1', '--directory', fixtureWeb], {stdio: 'ignore'});
let chrome, ws;
async function until(fn, label, ms = 30_000) {
  const stop = Math.min(deadline, Date.now() + ms);
  while (Date.now() < stop) {
    try {
      const result = await fn();
      if (result) return result;
    } catch (_) {}
    await sleep(250);
  }
  throw new Error('Timed out: ' + label);
}
try {
  await until(async () => (await fetch('http://127.0.0.1:8123/')).ok, 'fixture HTTP');
  chrome = spawn(chromePath, ['--headless=new','--no-sandbox','--disable-dev-shm-usage',
    '--no-first-run','--window-size=800,600','--remote-debugging-port=9222',
    '--user-data-dir='+dir,'http://127.0.0.1:8123/'], {stdio:'ignore'});
  const page = await until(async () => {
    const pages = await (await fetch('http://127.0.0.1:9222/json/list')).json();
    return pages.find(x => x.type === 'page' && x.url.startsWith('http://127.0.0.1:8123/'));
  }, 'Chrome page');
  ws = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise((resolve,reject) => {
    ws.addEventListener('open', resolve, {once:true});
    ws.addEventListener('error', reject, {once:true});
  });
  let id = 0;
  const waiting = new Map();
  ws.addEventListener('message', ev => {
    const msg = JSON.parse(ev.data);
    const pending = waiting.get(msg.id);
    if (!pending) return;
    waiting.delete(msg.id);
    if (msg.error) pending.reject(Error(JSON.stringify(msg.error)));
    else pending.resolve(msg.result);
  });
  const call = (method,params={}) => new Promise((resolve,reject) => {
    const n = ++id;
    waiting.set(n,{resolve,reject});
    ws.send(JSON.stringify({id:n,method,params}));
  });
  const evaluate = async expression => (await call('Runtime.evaluate', {expression, returnByValue:true})).result?.value;
  const status = async () => {
    const raw = await evaluate('window.studyDeckDictationProof');
    return raw ? JSON.parse(raw) : null;
  };
  await until(async () => (await status())?.phase === 'ready', 'Flutter fixture initialized', 45_000);
  for (const [theme,speed] of [[0,1],[2,0.75]]) {
    const coords = await evaluate(`(() => {const r=document.getElementById('play-${theme}').getBoundingClientRect();return [r.x+r.width/2,r.y+r.height/2]})()`);
    const [x,y]=coords;
    await call('Input.dispatchMouseEvent', {type:'mousePressed',x,y,button:'left',clickCount:1});
    await call('Input.dispatchMouseEvent', {type:'mouseReleased',x,y,button:'left',clickCount:1});
    let last = null;
    const stop = Math.min(deadline, Date.now() + 45_000);
    while (Date.now() < stop) {
      const current = await status();
      if (current?.theme === theme) {
        if (JSON.stringify(current) !== JSON.stringify(last)) console.log(JSON.stringify(current));
        last=current;
        if (current.phase==='passed' || current.phase==='failed') break;
      }
      await sleep(250);
    }
    if (last?.phase !== 'passed' || last.speed !== speed ||
        last.elapsed_ms < 1000 || !last.states?.includes('playing')) {
      throw new Error('Actual Chrome playback failed: '+JSON.stringify(last));
    }
  }
  console.log('PASS: 2/2 actual Chrome bundled media completions, trusted clicks; physical audibility not measured.');
} finally {
  ws?.close();
  chrome?.kill('SIGTERM');
  server.kill('SIGTERM');
  await sleep(500);
  try { rmSync(dir,{recursive:true,force:true}); } catch (_) {}
}
