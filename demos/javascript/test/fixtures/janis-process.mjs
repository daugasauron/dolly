import { spawn, spawnSync, execFile } from 'node:child_process';
import fs from 'node:fs';
import { setTimeout as delay } from 'node:timers/promises';

const root = process.argv[2];
const origin = process.argv[3];
const failures = [];
function assert(value, message) { if (!value) throw new Error(message); }
async function check(name, operation) {
  try { await operation(); console.log(`JANIS-PROCESS PASS: ${name}`); }
  catch (error) { failures.push(`${name}: ${error} ${error?.code ?? ''}`); console.log(`JANIS-PROCESS FAIL: ${name}: ${error.stack ?? error}`); }
}
function completion(child) {
  let stdout = Buffer.alloc(0), stderr = Buffer.alloc(0), error;
  child.stdout?.on('data', chunk => { stdout = Buffer.concat([stdout, Buffer.from(chunk)]); });
  child.stderr?.on('data', chunk => { stderr = Buffer.concat([stderr, Buffer.from(chunk)]); });
  child.on('error', value => { error = value; });
  return new Promise(resolve => child.once('close', (status, signal) => resolve({ status, signal, stdout, stderr, error })));
}

await check('provider errors survive standard Response reconstruction', async () => {
  const response = new Response('{"error":{"message":"provider failure"}}', { status: 429 });
  assert(response.status === 429 && !response.ok, 'response lost its error status');
  assert((await response.json()).error.message === 'provider failure', 'response body was lost');
});

await check('a WeakRef holds through a burst of jobs and lets go after it', async () => {
  const weak = new WeakRef({ held: true });
  await delay(500);
  assert(weak.deref()?.held, 'its target went between two jobs');
  await delay(800);
  assert(weak.deref()?.held, 'its target went although it was used');
  await delay(3000);
  assert(weak.deref() === undefined, 'its target never went');
});

await check('real PID, immediate launch and nonblocking event loop', async () => {
  const child = spawn('/bin/slop', ['-c', `/bin/echo started > ${root}/started; /bin/sleep 1`]);
  const done = completion(child);
  try {
    assert(child.pid > 2 && child.pid !== process.pid, `fake child PID ${child.pid}`);
    await delay(200);
    assert(fs.existsSync(`${root}/started`), 'child has not started');
    assert(child.exitCode === null, 'event loop blocked until exit');
  } finally { child.kill('SIGKILL'); await done; }
});
await check('creation-time cwd, exact environment, argv and sync input', async () => {
  const before = process.cwd();
  const result = spawnSync('/bin/slop', ['-c', '/bin/pwd; /bin/printf "%s:%s" "$VALUE" "$0"', 'argument'],
    { cwd: root, env: { VALUE: 'custom' }, encoding: 'utf8' });
  assert(result.status === 0 && result.stdout === `${root}\ncustom:argument`, String(result.stdout));
  assert(process.cwd() === before, 'spawn changed parent cwd');
  const identity = spawnSync('/usr/bin/janis', ['-e', 'console.log(process.pid + ":" + process.ppid)'], { encoding: 'utf8' });
  assert(identity.status === 0 && identity.stdout.trim() === `${identity.pid}:${process.pid}`, 'child/parent PID mismatch');
  const bytes = Buffer.from([0, 255, 1, 128]);
  const cat = spawnSync('/bin/cat', [], { input: bytes });
  assert(cat.status === 0 && cat.stdout.equals(bytes), 'binary sync input was lost');
});
await check('recursive mkdir tolerates another process winning directory creation', async () => {
  const directory = `${root}/mkdir-race`;
  const mkdir = Dolly.fsMkdir;
  Dolly.fsMkdir = path => { if (path === directory) mkdir(path); return mkdir(path); };
  try {
    fs.mkdirSync(directory, { recursive: true });
    assert(fs.statSync(directory).isDirectory(), 'concurrent creation was not accepted');
  } finally {
    Dolly.fsMkdir = mkdir;
    fs.rmSync(directory, { recursive: true, force: true });
  }
});
await check('bounded pipes carry binary stdin and both output streams', async () => {
  const child = spawn('/usr/bin/janis', ['-e', 'let x; while ((x=Dolly.readStdin(4096)).length) { Dolly.fsWrite(1,x,0,x.length); Dolly.fsWrite(2,x,0,x.length); }']);
  const done = completion(child);
  const bytes = Buffer.alloc(256 * 1024);
  for (let i = 0; i < bytes.length; ++i) bytes[i] = i & 255;
  child.stdin.end(bytes);
  const result = await done;
  assert(result.status === 0 && result.stdout.equals(bytes) && result.stderr.equals(bytes), 'pipe bytes were lost');
});
await check('a piped stdin data listener starts flowing without explicit resume', async () => {
  const child = spawn('/usr/bin/janis', ['-e',
    'process.stdin.on("data", chunk => process.stdout.write(chunk)); process.stdin.on("end", () => console.log("EOF"));']);
  const done = completion(child);
  child.stdin.end('rpc input\n');
  const result = await done;
  assert(result.status === 0 && result.stdout.toString() === 'rpc input\nEOF\n', 'stdin listener exited without consuming its pipe');
});
await check('a destroyed stdin is left to a child that inherits it', async () => {
  const child = spawn('/usr/bin/janis', ['-e',
    'const { stdin } = process; stdin.on("data", () => {}); stdin.once("data", () => { stdin.destroy(); require("node:child_process").spawn("/bin/cat", { stdio: "inherit" }); }); stdin.on("close", () => console.log("closed"));']);
  const done = completion(child);
  child.stdin.write('for the parent\n');
  child.stdout.once('data', () => child.stdin.end('for the child\n'));
  const result = await done;
  assert(result.status === 0 && result.stdout.toString() === 'closed\nfor the child\n', 'the child did not read what followed: ' + result.stdout);
});
await check('paused output stays in the kernel pipe until resumed', async () => {
  const child = spawn('/bin/slop', ['-c', '/bin/echo prefix; /bin/sleep .2; /bin/echo suffix']);
  const done = completion(child);
  let count = 0;
  child.stdout.on('data', () => { count++; });
  child.stdout.pause();
  await delay(100);
  assert(count === 0, 'paused stdout kept flowing');
  child.stdout.resume();
  const result = await done;
  assert(result.status === 0 && result.stdout.toString() === 'prefix\nsuffix\n', 'resume lost pipe data');
});
await check('live stdout and real signal termination', async () => {
  const child = spawn('/bin/slop', ['-c', '/bin/echo prefix; /bin/sleep 2']);
  const done = completion(child);
  const prefix = new Promise(resolve => child.stdout.once('data', resolve));
  await prefix;
  assert(child.exitCode === null, 'prefix delayed until exit');
  const started = Date.now();
  assert(child.kill('SIGTERM'), 'kill rejected a live child');
  const result = await done;
  assert(Date.now() - started < 700 && result.status === null && result.signal === 'SIGTERM', 'kill did not stop work with a signal exit');
  assert(!child.kill(), 'kill accepted a reaped child');
  assert(spawnSync('/bin/slop', ['-c', 'exit 130']).status === 130, 'normal exit mistaken for signal');
});
await check('child abort and deadlines stop work', async () => {
  const controller = new AbortController();
  const child = spawn('/bin/slop', ['-c', '/bin/sleep 2'], { signal: controller.signal });
  const done = completion(child);
  setTimeout(() => controller.abort(), 50);
  const started = Date.now();
  const result = await done;
  assert(Date.now() - started < 700 && result.signal === 'SIGTERM' && result.error?.name === 'AbortError', 'abort did not stop child');
  const timed = spawn('/bin/slop', ['-c', '/bin/sleep 2'], { timeout: 50 });
  const timeoutResult = await completion(timed);
  assert(timeoutResult.signal === 'SIGTERM', 'child timeout did not deliver its kill signal');
  const sync = spawnSync('/bin/sleep', ['2'], { timeout: 50 });
  assert(sync.signal === 'SIGTERM' && sync.error?.code === 'ETIMEDOUT', 'sync timeout was not reported');
  const execError = await new Promise(resolve => execFile('/bin/sleep', ['2'], { timeout: 50 }, resolve));
  assert(execError?.signal === 'SIGTERM', 'execFile reported success for a signal exit');
  const missing = await new Promise(resolve => execFile('/does-not-exist', [], resolve));
  assert(missing?.code === 'ENOENT', 'execFile did not report spawn failure');
});
await check('QuickJS CPU-loop polling preserves SIGTERM', async () => {
  const child = spawn('/usr/bin/janis', ['-e', 'print("ready"); for (;;) {}']);
  const done = completion(child);
  try {
    await new Promise(resolve => child.stdout.once('data', resolve));
    assert(child.kill('SIGTERM'), 'SIGTERM rejected');
    const result = await done;
    assert(result.status === null && result.signal === 'SIGTERM', 'interpreter consumed SIGTERM without terminating');
  } finally { child.kill('SIGKILL'); await done; }
});
await check('a detached child outlives its parent, a plain one does not', async () => {
  // The parent prints both pids, then has nothing more to do or is ended by a signal.
  const parent = ending => `const { spawn } = require("node:child_process");
    const pids = [false, true].map(detached => {
      const child = spawn("/bin/sleep", ["60"], { detached, stdio: "ignore" });
      child.unref();
      return child.pid;
    });
    console.log(pids.join(" "));
    ${ending};`;
  const runs = pid => { try { process.kill(pid, 0); return true; } catch (error) { if (error.code === 'ESRCH') return false; throw error; } };
  const ends = async pid => {
    for (const deadline = Date.now() + 5000; runs(pid); await new Promise(resolve => setTimeout(resolve, 20)))
      assert(Date.now() < deadline, `process ${pid} is left`);
  };
  for (const ending of ['', 'process.kill(process.pid, "SIGTERM"); setTimeout(() => {}, 5000)']) {
    const child = spawn('/usr/bin/janis', ['-e', parent(ending)]);
    let output = '';
    child.stdout.on('data', data => { output += data; });
    const result = await completion(child);
    assert(ending === '' ? result.status === 0 : result.signal === 'SIGTERM', `the parent ended otherwise: ${JSON.stringify(result)}`);
    const [plain, detached] = output.trim().split(' ').map(Number);
    await ends(plain);
    assert(runs(detached), 'the detached child ended with its parent');
    process.kill(-detached, 'SIGTERM');
    await ends(detached);
  }
});
await check('unsupported child options fail explicitly', async () => {
  for (const options of [{ uid: 1 }, { stdio: ['pipe', 'pipe', 'pipe', 'pipe'] }]) {
    const child = spawn('/bin/true', [], options);
    const result = await completion(child);
    assert(child.pid === undefined && result.error?.code === 'ENOTSUP',
      `unsupported options accepted: ${JSON.stringify(options)}`);
  }
});
await check('fetch redirect "error" fails redirects and "manual" is refused', async () => {
  assert((await fetch(`${origin}/fixture/http.txt`, { redirect: 'error' })).ok, 'redirect "error" broke a plain request');
  let error;
  try { await fetch(`${origin}/fixture/http-redirect`, { redirect: 'error' }); } catch (value) { error = value; }
  assert(error, 'redirect "error" followed a redirect');
  error = undefined;
  try { await fetch(`${origin}/fixture/http.txt`, { redirect: 'manual' }); } catch (value) { error = value; }
  assert(error instanceof TypeError, 'redirect "manual" was not refused');
});
await check('HTTP policy errors retain code, errno and request identity', async () => {
  let error;
  try { await fetch(`${origin}/not-allowed`); } catch (value) { error = value; }
  assert(error?.code === 'EACCES' && error.errno < 0 && error.requestId > 0,
    'HTTP policy denial lost its typed details');
  assert(/policy denied/.test(error.message), 'HTTP policy denial became a connection error');
  try { await fetch(`${origin}/${'x'.repeat(8192)}`); } catch (value) { error = value; }
  assert(error?.code === 'E2BIG' && /byte limit/.test(error.message), 'HTTP admission lost its byte-limit error');
});
await check('fetch preserves binary uploads, byte views and queued input ownership', async () => {
  const bytes = Uint8Array.from({ length: 256 }, (_, index) => index);
  const padded = new Uint8Array(260);
  padded.set(bytes, 2);
  for (const body of [bytes, bytes.buffer, padded.subarray(2, 258),
    new DataView(padded.buffer, 2, 256), new Uint16Array(bytes.buffer),
    Buffer.from(bytes), new Uint8Array(), '日本語\0😀']) {
    const expected = typeof body === 'string' ? new TextEncoder().encode(body) :
      ArrayBuffer.isView(body) ? new Uint8Array(body.buffer, body.byteOffset, body.byteLength) : new Uint8Array(body);
    const response = await fetch(`${origin}/fixture/bytes`, { method: 'POST', body });
    const actual = new Uint8Array(await response.arrayBuffer());
    assert(actual.length === expected.length && actual.every((byte, index) => byte === expected[index]),
      `upload changed bytes for ${body.constructor.name}`);
  }
  const owned = bytes.slice();
  const pending = fetch(`${origin}/fixture/bytes`, { method: 'POST', body: owned });
  owned.fill(0);
  const actual = new Uint8Array(await (await pending).arrayBuffer());
  assert(actual.every((byte, index) => byte === bytes[index]), 'queued fetch borrowed mutable input');
  assert(typeof Dolly.http === 'undefined', 'unused synchronous HTTP adapter remains');
});
await check('uploads larger than a process packet are staged; the body limit applies before dispatch', async () => {
  const url = `${origin}/fixture/bytes`;
  const body = new Uint8Array(1024 * 1024 + 1).fill(0xa5);
  const actual = new Uint8Array(await (await fetch(url, { method: 'POST', body })).arrayBuffer());
  assert(actual.length === body.length && actual.every(byte => byte === 0xa5), 'staged upload changed bytes');
  let error;
  try { await fetch(url, { method: 'POST', body: new Uint8Array(64 * 1024 * 1024 + 1) }); }
  catch (value) { error = value; }
  assert(error?.code === 'E2BIG' && error.requestId === 0, 'oversize upload was not rejected before dispatch');
});
await check('two fetches reach the server before either response completes', async () => {
  const responses = await Promise.all(Array.from({ length: 2 }, async (_, index) => {
    const response = await fetch(`${origin}/fixture/http-overlap?group=janis&request=${index}`);
    assert(response.ok, `HTTP status ${response.status}`);
    return response.text();
  }));
  assert(responses.every(body => body === 'OVERLAP-OK\n'), 'requests did not overlap at the server');
});
await check('queued HTTP abort never starts or cancels another request', async () => {
  const first = fetch(`${origin}/fixture/http.txt`).then(response => response.text());
  const controller = new AbortController();
  const reason = new Error('cancel queued fetch');
  const queued = fetch(`${origin}/fixture/never-requested`, { signal: controller.signal })
    .catch(error => error);
  controller.abort(reason);
  assert(await queued === reason, 'queued abort lost its reason');
  assert((await first).length > 0, 'queued abort cancelled the active request');
});
await check('an unread in-Wasm HTTP request does not block another fetch', async () => {
  const sequence = Dolly.httpStart('GET', `${origin}/fixture/http.txt`, '', null);
  const queued = fetch(`${origin}/fixture/http.txt`).then(response => response.text());
  try {
    assert((await queued).length > 0, 'another request blocked on an unread mailbox');
  } finally { Dolly.httpCancel(sequence); }
});
await check('requests from different processes overlap at the server', async () => {
  const children = Array.from({ length: 2 }, (_, index) => spawn('/usr/bin/janis', ['-e',
    `fetch(${JSON.stringify(`${origin}/fixture/http-overlap?group=children&request=${index}`)}).then(r=>r.text()).then(console.log)`]));
  const results = await Promise.all(children.map(completion));
  assert(results.every(result => result.status === 0 && result.stdout.toString().includes('OVERLAP-OK')),
    'child HTTP requests were serialized');
});
await check('pool saturation queues requests without stopping active transfers', async () => {
  const responses = await Promise.all(Array.from({ length: 18 }, async (_, index) => {
    const response = await fetch(`${origin}/fixture/http-overlap?group=saturation&request=${index}`);
    return response.status === 200 && await response.text() === 'OVERLAP-OK\n';
  }));
  assert(responses.every(Boolean), 'queued requests stopped the HTTP pump');
});
await check('killing a process cancels all its requests without cancelling a peer', async () => {
  const urls = ['child-one', 'child-two'].map(name => `${origin}/fixture/abort/${name}`);
  const child = spawn('/usr/bin/janis', ['-e',
    `Promise.all(${JSON.stringify(urls)}.map(async url=>{const r=await fetch(url);console.log('HEADERS');return r.text();})).then(console.log)`]);
  let output = '';
  child.stdout.on('data', chunk => { output += chunk.toString(); });
  const done = completion(child);
  try {
    const deadline = Date.now() + 5000;
    while (output.split('HEADERS').length < 3 && Date.now() < deadline) await delay(10);
    assert(output.split('HEADERS').length === 3, 'child did not start both streams');
    const peer = await fetch(`${origin}/fixture/abort/peer`);
    child.kill('SIGKILL');
    const result = await done;
    assert(result.signal === 'SIGKILL', 'child was not forcibly terminated');
    assert(await peer.text() === 'prefixsuffix', 'process cleanup cancelled a peer transfer');
  } finally { child.kill('SIGKILL'); await done; }
});
await check('HTTP deadline cancels before headers', async () => {
  const started = Date.now();
  let error;
  try { await fetch(`${origin}/fixture/abort/before`, { signal: AbortSignal.timeout(100) }); }
  catch (value) { error = value; }
  assert(error?.name === 'TimeoutError' && Date.now() - started < 1000, 'HTTP timeout did not expire');
});
await check('HTTP abort after headers errors the live body', async () => {
  const controller = new AbortController();
  const response = await fetch({ url: `${origin}/fixture/abort/body`, signal: controller.signal });
  const reader = response.body.getReader();
  assert(!((await reader.read()).done), 'no body prefix');
  controller.abort();
  let error;
  try { await reader.read(); } catch (value) { error = value; }
  assert(error?.name === 'AbortError', 'body continued after abort');
});
await check('reader cancellation releases the HTTP request', async () => {
  const response = await fetch(`${origin}/fixture/abort/cancel`);
  const reader = response.body.getReader();
  await reader.read();
  await reader.cancel();
});
await check('combined signals and timer promises abort mid-wait', async () => {
  const first = new AbortController(), second = new AbortController();
  const signal = AbortSignal.any([first.signal, second.signal]);
  const reason = new Error('selected reason');
  setTimeout(() => second.abort(reason), 20);
  let error;
  try { await delay(200, undefined, { signal }); } catch (value) { error = value; }
  assert(signal.reason === reason && error?.name === 'AbortError' && error.cause === reason, 'timer ignored mid-wait abort');
});
// A reply a child writes after a large event is read promptly: a pump drains
// what the child wrote, not one chunk (4 MB took 4.1 s at one chunk a pump).
await check('a line queued behind 4 MB of a child\'s output arrives within 2.5 s', async () => {
  const size = 4_000_000;
  const script = `const chunk = Buffer.alloc(65536, 65); let written = 0;
    function more() { while (written < ${size}) { const piece = chunk.subarray(0, Math.min(chunk.length, ${size} - written)); written += piece.length;
      if (!process.stdout.write(piece)) { process.stdout.once("drain", more); return; } } process.stdout.write("\\nRESPONSE\\n"); }
    more();`;
  const started = Date.now();
  const result = await completion(spawn('janis', ['-e', script], { stdio: ['ignore', 'pipe', 'inherit'] }));
  const elapsed = Date.now() - started;
  assert(result.status === 0 && result.stdout.length === size + 10 && result.stdout.subarray(-9).toString() === 'RESPONSE\n', `child output lost (${result.stdout.length} bytes, status ${result.status})`);
  assert(elapsed < 2500, `4 MB and its reply took ${elapsed} ms`);
});
if (failures.length) throw new Error(`Janis process/abort groups failed:\n${failures.join('\n')}`);
console.log('JANIS-PROCESS-OK');
