// Where the Seven Kingdoms test stops: each step's time, then what is alive after kill.
// In a checkout with the images default and seven-kingdoms: node probe.mjs CHECKOUT
const { browserTest } = await import(process.argv[2] + "/test/" + "browser.mjs");
const { snapshotDisplay } = await import(process.argv[2] + "/test/" + "browser.mjs");
await browserTest("probe", { image: "default", browsers: ["chromium"], timeout: 240_000 }, async ({ open }) => {
  const s = await open(), t0 = Date.now(), say = (...w) => console.log(((Date.now() - t0) / 1000).toFixed(1), ...w);
  const run = async (c, ms = 60000) => say(c.slice(0, 70), "=>", await Promise.race([s.submit(c).catch(e => e.message), new Promise(r => setTimeout(r, ms, "NO ANSWER"))]));
  await run("amy install seven-kingdoms");
  await run("seven-kingdoms -win > /tmp/7k.log 2>&1 & echo $! > /tmp/pid");
  for (let i = 0; i < 6; i++) { await new Promise(r => setTimeout(r, 3000)); await snapshotDisplay(s.page);
    say("display", await s.page.evaluate(() => { const { width, height } = displaySnapshot; return [width, height, new Set(new Uint32Array(displaySnapshot.getContext("2d").getImageData(0, 0, width, height).data.buffer)).size]; })); }
  await run("cat /proc/processes; tail -5 /tmp/7k.log");
  await run("kill $(cat /tmp/pid); sleep 3; cat /proc/processes", 20000);
  await run("kill -9 $(cat /tmp/pid); sleep 1; cat /proc/processes", 20000);
  say((await s.text()).slice(-1800));
});
