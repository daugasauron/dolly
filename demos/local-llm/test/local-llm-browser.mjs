// The local models on a hardware GPU. In Chrome and the installed Firefox: pi-local's engine on the
// bundled model (fixtures/local-llm.mjs), whose compute is each browser's own WebGPU. Then in Chrome a
// new user's path: Pi's agent loop does a task with the bundled model; in Pi a second model is
// installed and chosen with /local and does a task, and its context size, changed there, loads it
// again. No request leaves the page's origin.
// Usage: [DOLLY_BROWSER=chromium|firefox] node demos/local-llm/test/local-llm-browser.mjs
import assert from 'node:assert/strict';
import {browsers} from '../../browsers.mjs';
import {delay,demoTest,recoveryPrompt} from '../../browser.mjs';

if(!process.env.DISPLAY){console.log('local-llm: skipped: needs a GPU window on DISPLAY');process.exit(77);}

// The model pi-local bundles, and the package the user installs next.
const model='qwen3.5-2b',second='lfm3';
const fixtures=Object.fromEntries(['local-llm','agent-proof'].map(name=>[`${name}.mjs`,`demos/local-llm/test/fixtures/${name}.mjs`]));

// CSP denies external model servers without disabling the browser HTTP cache.
for(const browser of browsers)await demoTest('local-llm',{image:'pi-local',browser,webgpu:'window',timeout:900_000,
  server:{fixtures,responseHeaders:{'content-security-policy':"connect-src 'self'"}}},async({server,open})=>{
  const errors=[],requests=[];
  const terminal=await open({prompt:null,policy:{rules:[{origin:server.origin,methods:['GET']}]},viewport:{width:1280,height:840},setup:page=>{
    page.on('pageerror',error=>errors.push(String(error)));
    page.on('request',request=>requests.push(request.url()));
  }});
  const {page,text,submit,run}=terminal;
  const until=async(pattern,label,timeout=120_000)=>{
    for(const end=Date.now()+timeout;;await delay(500)) {
      const visible=await text().catch(()=>''); // the screen may not answer while a model step runs
      if(pattern.test(visible))return visible;
      assert.ok(Date.now()<end,`no ${label}:\n${visible}`);
    }
  };
  // Pi's start screen names its model, dolly-tools' sandbox line and /local; it draws its footer
  // before it reads keys.
  const started=async()=>{
    for(const line of [new RegExp(model.replaceAll('.','\\.')),/sandbox/,/\/local chooses/])await until(line,`${line} on Pi's start screen`);
    await delay(2000);
  };
  await started();
  await page.keyboard.press('Control+d');
  await terminal.prompt(recoveryPrompt);
  await run('dolly-llama --check');
  await run(`for name in local-llm agent-proof; do curl -fsS ${server.origin}/fixture/$name.mjs -o /tmp/$name.mjs || exit 1; done`);
  // Answers, a tool call and its result, the evaluated prompt reused, a cancel and a restart.
  await run(`janis /tmp/local-llm.mjs ${model}`);

  if(browser==='chromium') {
    // Pi's own agent loop on the local model: several distinct tool calls and a final answer.
    const task='List the files in /workspace, write hello.c that prints the numbers 1 to 5, compile it with cc -o hello hello.c, run ./hello and tell me its output.';
    // A 2B model sometimes errs on its own; a harness fault fails every attempt.
    for(let attempt=1;;attempt++) {
      // A run that fails shows where Pi was: the end of its events.
      const ran=await submit(`timeout 600 pi --mode json -p '${task}' > /tmp/agent.jsonl`);
      if(ran!==0) { await submit('tail -c 1500 /tmp/agent.jsonl; echo'); assert.fail(`pi exited ${ran}\n${await text()}`); }
      const status=await submit('janis /tmp/agent-proof.mjs /tmp/agent.jsonl');
      console.log('agent task attempt',attempt,(await text()).match(/AGENT-PROOF-\S+.*/)?.[0]);
      if(status===0)break;
      assert.ok(attempt<3,await text());
      await run('rm -f /workspace/hello /workspace/hello.c /workspace/a.out');
    }

    // From here on the keyboard only, in Pi.
    // Pi's editor: the rows between the screen's last two rules (its tool calls' boxes above draw
    // the same), without whitespace (it wraps). What is typed there is sent once the editor shows it,
    // else the test says what the editor holds.
    const editor=async()=>{const rows=(await text()).split('\n'),rules=rows.flatMap((row,index)=>/^─{20}/.test(row)?[index]:[]);
      return rules.length>=2?rows.slice(rules.at(-2)+1,rules.at(-1)).join('').replace(/\s/g,''):null;};
    const type=async(value,{inEditor=true}={})=>{
      await page.locator('#keyboard').focus();
      await page.keyboard.type(value,{delay:10});
      for(const end=Date.now()+30_000;inEditor&&await editor()!==value.replace(/\s/g,'');await delay(100))
        assert.ok(Date.now()<end,`Pi's editor holds ${JSON.stringify(await editor())} after ${JSON.stringify(value)} was typed:\n${await text()}`);
      await page.keyboard.press('Enter');
    };
    // A turn is over when Pi worked and then shows no work for a while.
    const turn=async words=>{
      await type(words);
      await until(/Working/,'working model',60_000);
      for(let quiet=0,end=Date.now()+300_000;quiet<4;await delay(500)) {
        // The model may show the file with show_html, which waits until the user closes its
        // popup (round 11f: the turn waited ten minutes): the user closes it.
        await page.locator('#html-popup').getByRole('button',{name:'Close'}).click({timeout:100}).catch(()=>{});
        quiet=/Working/.test(await text().catch(()=>'Working'))?0:quiet+1;
        assert.ok(Date.now()<end,`the turn did not end:\n${await text().catch(()=>'')}`);
      }
    };
    // Moves the selector's arrow to the row holding text, then takes it.
    const choose=async row=>{
      for(let moves=0;!(await text()).split('\n').some(line=>line.includes('→') && line.includes(row));moves++) {
        assert.ok(moves<24,`no row ${row}:\n${await text()}`);
        await page.keyboard.press('ArrowDown');await delay(150);
      }
      await page.keyboard.press('Enter');
    };
    await run('clear');
    const pi=terminal.start('pi');
    await started();
    await type('/local');
    await until(/Local models · this GPU adapter runs/,'/local');
    assert.match(await text(),new RegExp(`${model} · [\\d.]+ GB GPU memory · in use`));
    assert.match(await text(),new RegExp(`${second} · [\\d.]+ GB GPU memory · not installed`));
    await choose(`${second} ·`);
    await until(new RegExp(`amy install ${second}`),'install question');
    await page.keyboard.press('Enter');
    await until(/Using /,'installed model',300_000);
    // A small model may need a second ask, in a new session: a reply it ran on with fills the
    // context, and Pi then cuts the next replies short.
    for(let attempt=1;;attempt++) {
      await turn('Create /workspace/second.txt containing the word dolly, then show it with cat.');
      await type(`! grep -q dolly /workspace/second.txt && printf 'FILE${attempt}-%s\\n' WRITTEN || printf 'FILE${attempt}-%s\\n' MISSING`);
      if((await until(new RegExp(`FILE${attempt}-(WRITTEN|MISSING)`),'file check')).includes(`FILE${attempt}-WRITTEN`))break;
      assert.ok(attempt<3,`second.txt was not written:\n${await text()}`);
      await type('/new');await delay(2500);
    }
    await until(new RegExp(`${second} · [\\d.]+ tokens/s`),'rate of the second model');
    // Its context size, set through /local: Pi's window follows, and the next prompt ends the
    // loaded engine and loads the model with it.
    await type('/local');await until(/Local models/,'/local');
    await choose('Parameters of');await until(/contextWindow =/,'parameters');
    await choose('contextWindow =');await until(/contextWindow for/,'contextWindow question');
    await type('12288',{inEditor:false});await until(/contextWindow = 12288/,'changed contextWindow');
    await page.keyboard.press('Escape');
    await until(/\/12k/,'context in the footer');
    await turn('Say hi.');
    await page.keyboard.press('Control+d');
    assert.equal(await pi.done,0);
    await run(`amy installed | grep -q "^${second} "`);
    await run(`grep -q '"contextWindow": 12288' /home/dolly/.pi/agent/models.json && grep -q 'n_ctx *= 12288' /home/dolly/.cache/dolly-llm/engine.log`);
  }
  assert.deepEqual(requests.filter(url=>new URL(url).origin!==server.origin),[],'Local models attempted external network access');
  assert.deepEqual(errors,[]);
});
