import assert from "node:assert/strict";
import { browserTest, composed, runSteps, workbench } from "./browser.mjs";
import toolchain from "./cases/toolchain.json" with { type: "json" };

// Git, download and the rest of the toolchain image's tools are used below.
const image = process.env.DOLLY_IMAGE ?? "system";
await browserTest("core", { image, browsers: ["chromium"] }, async ({ server, open }) => {
  const { page, submit } = await open({ ...await composed(toolchain.hosts, toolchain.packages, { base: toolchain.image }), policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  const starts = [];
  const recordRequest = request => { if (/^https?:/.test(request.url())) starts.push(request.url()); };
  page.context().on("request", recordRequest);
  // Routing disables the HTTP cache too; process creation must use retained
  // code bytes, including the first run of an executable such as Git.
  await page.context().route("**/*", route => route.abort());
  try {
    assert.equal(await submit("mkdir /tmp/core-offline && git -C /tmp/core-offline init && git -C /tmp/core-offline rev-parse --git-dir && echo fresh > /tmp/core-offline/value && cat /tmp/core-offline/value && rm -rf /tmp/core-offline"), 0);
    assert.deepEqual(starts, [], "process startup made HTTP requests");
  } finally {
    await page.context().unroute("**/*");
    page.context().off("request", recordRequest);
  }
  for (const fixture of ["process-wrong-call", "process-wrong-start", "process-wrong-memory"]) {
    assert.equal(await submit(`curl -fsS ${server.origin}/fixture/${fixture}.wasm -o /tmp/core-invalid`), 0);
    assert.equal(await submit("/tmp/core-invalid"), 126, fixture);
  }
  assert.equal(await submit("rm /tmp/core-invalid"), 0);
  await runSteps(submit, toolchain);
  // A program's HTTP goes through the broker to the test server.
  assert.equal(await submit(`DOLLY_PROCESS_HTTP_CHECK_URL=${server.origin}/fixture/http.txt ./http-check`), 0);
  assert.equal(await submit(`cd /workspace && rm -rf ${toolchain.directory}`), 0);
  const cancelledBefore = server.cancelledRequests;
  for (const command of [
    "sleep 30; echo bad > /tmp/core-interrupted",
    // A pipeline's programs start together; what follows the pipeline does not run.
    "sleep 30 | cat; echo bad > /tmp/core-interrupted",
    "(sleep 30) | /bin/slop -c 'echo bad > /tmp/core-interrupted'",
    'echo "$(sleep 30)" "$(echo bad > /tmp/core-interrupted)"',
    'for item in "$(sleep 30)" "$(echo bad > /tmp/core-interrupted)"; do echo bad > /tmp/core-interrupted; done',
    `curl -fsS ${server.origin}/fixture/slow; echo bad > /tmp/core-interrupted`,
    // /dev/stdin is the process's terminal descriptor, not a kernel read.
    "cat /dev/stdin; echo bad > /tmp/core-interrupted",
  ]) {
    await page.evaluate(text => {
      globalThis.interruptedStatus = null;
      void __dolly.submit(text).then(status => { globalThis.interruptedStatus = status; });
    }, command);
    await page.waitForFunction(() => __dolly.terminal.foregroundInterruptible());
    if (command.includes("/fixture/slow")) await page.waitForFunction(() => __dolly.httpActive);
    await page.locator("#keyboard").focus();
    await page.keyboard.press("Control+c");
    await page.waitForFunction(() => globalThis.interruptedStatus !== null, null, { timeout: 5000 });
    assert.equal(await page.evaluate(() => globalThis.interruptedStatus), 130, command);
    assert.equal(await submit("test ! -e /tmp/core-interrupted"), 0, command);
  }
  await page.waitForFunction(() => !__dolly.httpActive);
  assert.equal(server.cancelledRequests, cancelledBefore + 1, "cancelled HTTP response stayed open");
  assert.equal(await submit(`mkdir /tmp/core-tar; curl -fsS ${server.origin}/fixture/root.tar -o /tmp/core.tar && tar -xf /tmp/core.tar -C /tmp/core-tar && test "$(cat /tmp/core-tar/dated/file)" = 'root preserved' && ` +
    // Members get their recorded times, a directory after the file created in it.
    `test "$(stat -c %Y /tmp/core-tar/dated/file)" = 1200000000 && test "$(stat -c %Y /tmp/core-tar/dated)" = 1000000000 && rm -rf /tmp/core-tar /tmp/core.tar`), 0);
  // An archive may end after a member, without its two blocks of zeros; one cut inside a member or a header is refused.
  assert.equal(await submit(`mkdir /tmp/core-tar; curl -fsS ${server.origin}/fixture/root.tar -o /tmp/core.tar && dd if=/tmp/core.tar of=/tmp/core-ended.tar bs=512 count=4 && ` +
    `tar -xf /tmp/core-ended.tar -C /tmp/core-tar && test "$(cat /tmp/core-tar/dated/file)" = "root preserved" && read=0; for cut in 5 7; do ` +
    `dd if=/tmp/core.tar of=/tmp/core-cut.tar bs=256 count=$cut; tar -xf /tmp/core-cut.tar -C /tmp/core-tar 2> /dev/null && read=1; done; ` +
    `rm -rf /tmp/core-tar /tmp/core.tar /tmp/core-ended.tar /tmp/core-cut.tar; test $read = 0`), 0);
  // A file that is no tar archive is refused; gzip data, short or not, is refused with
  // the command that reads it here, and a file that is neither gets no such command.
  const reads = file => `gzip -dc ${file} | tar -xf -`;
  assert.equal(await submit("cd /tmp && printf 'not an archive at all\\n' > junk.tar && printf '\\037\\213\\010' > short.tgz && " +
    "{ printf '\\037\\213\\010\\000'; cat /bin/slop; } > long.tgz && said=no && ! tar -xf junk.tar 2> err && " +
    "! grep -q 'gzip -dc' err && said=yes; for name in short long; do ! tar -xf $name.tgz 2> err && " +
    `grep -qF "${reads("$name.tgz")}" err || said=no; done; rm junk.tar short.tgz long.tgz err; test $said = yes`), 0);
  // It has no -z: given one, it gives the command that reads gzip data here, naming the archive where there is one.
  for (const [options, file] of [["-xzf x.crate", "x.crate"], ["-zxf x.crate -C /tmp", "x.crate"], ["xzf x.crate", "x.crate"], ["-z", "FILE"]]) {
    assert.equal(await submit(`tar ${options} 2> /tmp/err; test $? = 1 && grep -qF '${reads(file)}' /tmp/err && rm /tmp/err`), 0, options);
  }
  assert.equal(await submit("printf 'needle\\n' > /tmp/core-search; grep -q needle /tmp/core-search && test \"$(find /tmp -maxdepth 1 -name core-search)\" = /tmp/core-search && rm /tmp/core-search"), 0);
  assert.equal(await submit([
    "mkdir -p /tmp/core-commands/a /tmp/core-commands/b /tmp/core-commands/many && cd /tmp/core-commands",
    "test \"$(echo --)\" = -- && test -x /tmp && ! test -x /tmp/no-such-file && [ \\( -d / -a ! -f / \\) -o -z x ]",
    "printf 'gr\\303\\274\\303\\237e\\n' > utf8 && test \"$(file -b utf8)\" = 'UTF-8 Unicode text'",
    "printf abcdef > dd.txt && printf XY | dd of=dd.txt bs=1 seek=2 conv=notrunc && test \"$(cat dd.txt)\" = abXYef",
    "printf XY | dd of=dd.txt bs=1 seek=1 && test \"$(cat dd.txt)\" = aXY && test \"$(tail -c 2 dd.txt)\" = XY && test \"$(hostname)\" = dolly",
    "timeout 0 sleep 1",
    // sleep takes a fraction of a second; Slop's time reports on the shell's stderr.
    "slop -c 'time sleep 0.1' 2> sleep-time && awk '$1 == \"real\" { seconds = $2 } END { exit !(seconds >= 0.1 && seconds < 1) }' sleep-time",
    "timeout 60 sh -c 'echo x >&3' 3> fd3 && test \"$(cat fd3)\" = x",
    "printf 'one\\n' > a/file && printf 'two\\n' > b/file && { diff -u a/file b/file > change.patch; test $? -eq 1; }",
    "cd a && ! patch file < ../change.patch && test \"$(cat file)\" = one && patch -p1 < ../change.patch && test \"$(cat file)\" = two && cd ..",
    "cd many && seq 1 600 | xargs touch && cd ..",
    "touch -t 198001030000 past && touch -t 203012312359 future && touch recent && " +
      "test \"$(stat -c %Y past)\" -lt \"$(stat -c %Y recent)\" && test \"$(stat -c %Y recent)\" -lt \"$(stat -c %Y future)\"",
    "! find many -type f -exec slop -c 'printf \"%s\\n\" \"$@\" >> exec.log; exit 1' slop {} +",
    "test \"$(sort -u exec.log | sed -n '$=')\" = 600",
    "test \"$(seq 1 100000 | xargs echo | sed -n '$=')\" -gt 1",
    "test \"$(seq 1 100000 | xargs echo | tr ' ' '\\n' | sed -n '$=')\" = 100000",
    "cd / && rm -rf /tmp/core-commands",
  ].join(" && ")), 0, "POSIX command behavior");
  assert.notEqual(await submit(`curl -fsS ${server.origin}/denied`), 0);
  assert.equal(server.requests.has("/denied"), false, "denied userspace HTTP reached the host server");
  // Only images declaring build@0 reach the page's build service.
  assert.notEqual(await submit("curl -fsS -d 'DOLLY 8' https://build.dolly.invalid/v1/builds"), 0);
  assert.equal(await page.locator("#image-build").count(), 0);
  // Wasm only offers downloads: each needs a click, and the queue is bounded.
  const automatic = page.waitForEvent("download", { timeout: 1000 }).then(() => true, () => false);
  assert.equal(await submit("download /etc/dolly/Dollyfile"), 0);
  assert.equal(await automatic, false, "download started without a click");
  const saved = page.waitForEvent("download");
  await page.click("#downloads button");
  assert.equal((await saved).suggestedFilename(), "Dollyfile");
  for (let index = 0; index < 4; index++) assert.equal(await submit("download /etc/dolly/Dollyfile"), 0);
  assert.notEqual(await submit("download /etc/dolly/Dollyfile"), 0, "download prompts are unbounded");
  for (let index = 0; index < 4; index++) await page.getByRole("button", { name: "Dismiss" }).first().click();
  assert.equal(await page.locator("#downloads").isHidden(), true);
  assert.deepEqual(await page.evaluate(async () => {
    const { saveImageArtifact, loadImageArtifactDescriptor, IMAGE_CACHE_MAX_ENTRIES } = await import("/site/image-artifact.mjs");
    const { DOLLY_IMAGE_BUILD_ID: buildId } = await import("/dist/dolly-image-build-id.mjs");
    const recipe = index => index.toString(16).padStart(64, "0"), kept = [];
    const save = index => saveImageArtifact({ buildId, recipeSha256: recipe(index), sha256: "a".repeat(64), inputs: [],
      hostRequirements: [], byteLength: 16, bytes: new Blob([new Uint8Array(16)]) }, `custom:bound-${index}`);
    await save(0);
    // Another version's page keeps its images in the same cache: a save here
    // leaves them, even one in the slot this runtime writes next.
    const images = async (mode, use) => {
      const database = await new Promise((resolve, reject) => {
        const request = indexedDB.open("dolly-image-artifacts-v3", 3);
        request.onsuccess = () => resolve(request.result); request.onerror = () => reject(request.error);
      });
      try {
        return await new Promise((resolve, reject) => {
          const request = use(database.transaction("images", mode).objectStore("images"));
          request.onsuccess = () => resolve(request.result); request.onerror = () => reject(request.error);
        });
      } finally { database.close(); }
    };
    await images("readwrite", store => store.put({ id: "another-runtime:image", buildId: "another-runtime", slot: "custom:bound-1",
      byteLength: 16, savedAt: performance.timeOrigin + performance.now() + 3600_000 }));
    for (let index = 1; index <= IMAGE_CACHE_MAX_ENTRIES; index++) await save(index);
    for (let index = 0; index <= IMAGE_CACHE_MAX_ENTRIES; index++) kept.push(!!await loadImageArtifactDescriptor(recipe(index)));
    return [kept[0], kept.filter(Boolean).length === IMAGE_CACHE_MAX_ENTRIES - 1, !!await images("readonly", store => store.get("another-runtime:image"))];
  }), [false, true, true], "image cache exceeded its entry bound or dropped another runtime's image");
  // Without an embedding policy every HTTP(S) destination is reachable,
  // the page's own origin included.
  const defaults = await open(await workbench());
  assert.equal(await defaults.submit(`curl -fsS ${server.origin}/fixture/http.txt -o /dev/null`), 0);
  assert.equal(await defaults.submit(`curl -fsS ${server.origin}/Dollyfile-system -o /tmp/source && grep -qx 'TOOLCHAIN system' /tmp/source`), 0);
});
