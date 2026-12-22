// CPython as a session gets it: default, amy, and pip building a C extension
// from its sdist with the compiler the package brings and Ninja. Its REPL,
// output streaming, children, signals, termios, shutil, ctypes, and pip,
// urllib.request and requests over the HTTP broker against pinned PyPI files
// served from the test server; a C program that embeds it.
// Usage: [DOLLY_BROWSER=firefox] node demos/python/test/python-browser.mjs
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createReadStream } from "node:fs";
import { basename } from "node:path";
import { gzipSync } from "node:zlib";
import { demoTest } from "../../browser.mjs";
import { tarEntry } from "../../rust/test/fixtures/cargo.mjs";

const projectDir = new URL("../../..", import.meta.url).pathname;
const wheelhouse = new Map([
  ["a0/f4/c67b0b3f1b9245e8d266f0f112c500d50e5b4e83cb6f3b71b6528104182a/requests-2.34.2-py3-none-any.whl", "2a0d60c172f83ac6ab31e4554906c0f3b3588d37b5cb939b1c061f4907e278e0"],
  ["fc/ad/d07d7862a62ffa6d79d68074d14823243dd235a77c45262acbf6adeb28bf/charset_normalizer-3.5.2-py3-none-any.whl", "b6b751274acb69d77b3323d6b7dbaa3c7fdfc1eb829b7eb61d262f32e1af9685"],
  ["58/a2/bb081bab032533a855d44de1d56f8e8426114ff1ba5d1f07a438a0a654f8/idna-3.20-py3-none-any.whl", "ab7ae7122974553370f0bdb919e1a960b2cd1bc1ef0276416d896db81c14582c"],
  ["92/9d/c4e665119135114480843e7ab388fa94d8480650450e6f8e26b70d323a4c/urllib3-2.8.0-py3-none-any.whl", "0cf3cae568d36aa9576b28dfb35f11328f1cb974ca7647d9475ebb86c75ac6e3"],
  ["0b/a7/71ac2cff56fec219ed242bb11b8efb69fcc4bec75db06fb7bfe35de520e6/certifi-2026.7.22-py3-none-any.whl", "62f22742b58a1a33014a2b6b706588a8d7e2a88ae7bd1a6ebe8c992928483775"],
  ["37/35/26a6c96ed91fa3baacd64da82f279bc282eade45003c00d99293332b45e1/meson_python-0.22.0-py3-none-any.whl", "0ce9fa40bb8bfaecccba97347063970e1a18cca2730d6e68a341dc0b73b284a4"],
  ["57/99/36cd25f9598eef70db97577440a70a360af505f6f01c2338a18d1556079c/meson-1.12.1-py3-none-any.whl", "930bc7542cbd9f57009e182fd014eba48cf1a0180a7b9006d2d32d8f168d8b02"],
  ["b9/8e/d883718e872abc214ba053f60f7e6edc2abd5ffbd1544beb01a9c92ddd3c/pyproject_metadata-0.12.1-py3-none-any.whl", "f7162d580a96386a8eb096da06215f981f547d1490f03055ef99e323bc2da427"],
  ["63/34/ba1c580383c9eada3711951fef0795c80b829a078d72188184bcab9dd527/packaging-26.3-py3-none-any.whl", "d7193f7c8e4e93f444fde0262bf90af30e16fa0ad0ad44cb553c87339b23cd1c"],
].map(([path, sha256]) => [basename(path), execFileSync("bash", ["scripts/fetch-verified-file.sh",
  `https://files.pythonhosted.org/packages/${path}`, sha256, `.cache/python-wheelhouse/${basename(path)}`],
{ cwd: projectDir, encoding: "utf8" }).trim()]));
// A Meson project of one C extension, as NumPy is one of many.
const sdist = gzipSync(Buffer.concat([...Object.entries({
  "pyproject.toml": '[build-system]\nbuild-backend = "mesonpy"\nrequires = ["meson-python"]\n[project]\nname = "dolly-probe"\nversion = "1.0"\n',
  "PKG-INFO": "Metadata-Version: 2.1\nName: dolly-probe\nVersion: 1.0\n",
  "meson.build": "project('dolly-probe', 'c', version: '1.0')\nimport('python').find_installation(pure: false)" +
    ".extension_module('dolly_probe', 'dolly_probe.c', install: true)\n",
  "dolly_probe.c": `#include <Python.h>
static PyObject *answer(PyObject *self, PyObject *none) { return PyLong_FromLong(42); }
static PyMethodDef methods[] = {{"answer", answer, METH_NOARGS, NULL}, {NULL}};
static struct PyModuleDef module = {PyModuleDef_HEAD_INIT, "dolly_probe", NULL, -1, methods};
PyMODINIT_FUNC PyInit_dolly_probe(void) { return PyModule_Create(&module); }
`,
}).map(([name, text]) => tarEntry(`dolly_probe-1.0/${name}`, text)), Buffer.alloc(1024)]));
const gzipText = gzipSync("DECODED-BY-THE-BROWSER\n".repeat(64));
// A pip --find-links page and its files, and a gzip response which, read
// cross-origin, hides its Content-Encoding but not the encoded Content-Length.
function handle(request, response, path, headers) {
  const file = wheelhouse.get(path.slice("/fixture/wheels/".length));
  if (path === "/fixture/gzip") {
    response.writeHead(200, { ...headers, "access-control-allow-origin": "*", "content-encoding": "gzip",
      "content-length": gzipText.length, "content-type": "text/plain" });
    response.end(gzipText);
  } else if (path === "/fixture/wheels") {
    response.writeHead(200, { ...headers, "content-type": "text/html" });
    response.end([...wheelhouse.keys(), "dolly_probe-1.0.tar.gz"].map(name => `<a href="/fixture/wheels/${name}">${name}</a>`).join("\n"));
  } else if (path === "/fixture/wheels/dolly_probe-1.0.tar.gz") {
    response.writeHead(200, { ...headers, "content-type": "application/octet-stream" }).end(sdist);
  } else if (path.startsWith("/fixture/wheels/") && file) {
    response.writeHead(200, { ...headers, "content-type": "application/octet-stream" });
    createReadStream(projectDir + file).pipe(response);
  } else return false;
  return true;
}

const fixtures = {
  "python-process.py": "demos/python/test/fixtures/python-process.py",
  "python-http.py": "demos/python/test/fixtures/python-http.py",
  "python-shutil.py": "demos/python/test/fixtures/python-shutil.py",
  "python-sockets.py": "demos/python/test/fixtures/python-sockets.py",
};
await demoTest("python", { image: "default", browser: process.env.DOLLY_BROWSER, timeout: 600_000, server: { fixtures, handle } }, async ({ server, open }) => {
  const { page, run, start, waitText, input } = await open({ policy: { rules: [
    { origin: server.origin, pathPrefix: "/fixture/", methods: ["GET", "POST"] },
    { origin: server.origin.replace("127.0.0.1", "localhost"), path: "/fixture/gzip" },
  ] } });
  // default holds neither a compiler nor Ninja. The package brings the compiler; Ninja is a Meson
  // project's need, and the session installs it: without one, meson-python asks the index for a
  // ninja to build, and pip fails.
  await run("! cc --version 2> /dev/null && amy install python && ! ninja --version 2> /dev/null && amy install ninja curl");
  const scratch = "/tmp/dolly-python-test";
  await run(`mkdir ${scratch} && cd ${scratch} && for name in ${Object.keys(fixtures).join(" ")}; do curl -fsS ${server.origin}/fixture/$name -o $name || exit 1; done`);
  await run(`python python-process.py ${scratch}`);
  await run(`python python-shutil.py ${scratch}`);

  const repl = start("python");
  await waitText(/>>>/);
  await input('print("PYTHON-REPL-" + "LIVE")\r');
  await waitText(/PYTHON-REPL-LIVE/);
  assert.equal(repl.status, null, "Python exited instead of prompting again");
  await input("\x04");
  assert.equal(await repl.done, 0);

  // input() reads a line as typed at the terminal: shown, edited, ended by Enter.
  const asked = start("python -c 'print(\"PYTHON-GOT-\" + input(\"name? \"))'");
  await waitText(/name\? /);
  await input("pyx\x7fthon\r");
  await waitText(/PYTHON-GOT-python/);
  assert.equal(await asked.done, 0);

  // Ctrl+C's SIGINT ends signal.pause() with KeyboardInterrupt.
  const paused = start("python -c 'import signal; print(\"PYTHON-\" + \"PAUSED\", flush=True); signal.pause()'");
  await waitText(/PYTHON-PAUSED/);
  await page.waitForFunction(() => __dolly.terminal.foregroundInterruptible());
  await page.locator("#keyboard").focus();
  await page.keyboard.press("Control+c");
  assert.equal(await paused.done, 130);
  await waitText(/KeyboardInterrupt/);

  const streaming = start("python -c 'import time; time.sleep(1); print(\"PYTHON-STREAM-\" + \"ONE\", flush=True); time.sleep(2); print(\"PYTHON-STREAM-\" + \"TWO\", flush=True)'");
  await waitText(/PYTHON-STREAM-ONE/);
  assert.equal(streaming.status, null, "Python output appeared only after exit");
  assert.equal(await streaming.done, 0);
  // A process-local DSO lookup, an FFI call and a closure; ctypes' default restype (int)
  // over a 64-bit result, and a 64-bit restype over an int result.
  await run("python -c 'import ctypes; assert ctypes.CDLL(None).strlen(b\"dolly\") == 5; libc = ctypes.CDLL(None); libc.abs.restype = ctypes.c_int64; assert libc.abs(-3) == 3'");
  await run("python -c 'import ctypes; libc = ctypes.CDLL(None); libc.strlen.argtypes = [ctypes.c_char_p]; libc.strlen.restype = ctypes.c_size_t; assert libc.strlen(b\"dolly\") == 5; callback = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_int)(lambda value: value + 1); assert callback(41) == 42'");
  // sqlite3, bz2 and lzma, linked from the sqlite, bzip2 and xz packages.
  await run("python -c 'import sqlite3, bz2, lzma; db = sqlite3.connect(\"/tmp/python.db\"); db.execute(\"create table t (v)\"); db.execute(\"insert into t values (42)\"); db.commit(); db.close(); " +
    "assert sqlite3.connect(\"/tmp/python.db\").execute(\"select v from t\").fetchone() == (42,); data = b\"dolly\" * 100; " +
    "assert bz2.decompress(bz2.compress(data)) == data and lzma.decompress(lzma.compress(data)) == data'");
  // Every id is 0: a program sees root, as Dolly's libc says.
  await run("python -c 'import os; assert (os.getuid(), os.geteuid(), os.getgid(), os.getegid()) == (0, 0, 0, 0)'");
  await run("python -c 'import socket; socket.socket()'", 1);
  await run("python python-sockets.py");

  // Stock pip resolves and installs a package with dependencies over the broker.
  const pip = `pip install --no-index --find-links ${server.origin}/fixture/wheels/`;
  await run(`${pip} requests`);
  await run(`python python-http.py ${server.origin}`);
  await run(`python -m venv venv && venv/bin/${pip} idna`);
  await run(`${pip} dolly-probe && python -c 'import dolly_probe; assert dolly_probe.answer() == 42'`);

  // A program that embeds Python links libpython with what its built-in modules link (README).
  await run("amy install sqlite bzip2 xz zlib");
  await run("printf '%s\\n' '#include <Python.h>' 'int main(void) { Py_Initialize();' " +
    "'int status = PyRun_SimpleString(\"import sqlite3, hashlib, pyexpat, bz2, lzma, zlib; print(6 * 7)\");' " +
    "'Py_Finalize(); return status != 0; }' > /tmp/embed.c");
  await run("cc -pthread /tmp/embed.c -I/usr/include/python3.14 -o /tmp/embed -lpython3.14 -lffi -llzma -lbz2 -lsqlite3 -lcurl " +
    "-L/usr/lib/python3.14/embed -lpyexpat -lHacl_HMAC -lHacl_Hash_BLAKE2 -lHacl_Hash_MD5 -lHacl_Hash_SHA1 -lHacl_Hash_SHA2 -lHacl_Hash_SHA3 " +
    "-lz -lm && test \"$(/tmp/embed)\" = 42");
  await run(`cd /workspace && rm -rf ${scratch}`);
});
