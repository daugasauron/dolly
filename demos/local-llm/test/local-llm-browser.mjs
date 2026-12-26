// The local models on a hardware GPU, in Chrome and the installed Firefox, as somebody meets them who opens
// pi-local for the first time: Pi shows the models, Enter downloads the recommended one, which goes onto the
// card, and the first example is done. In Chrome also the engine by itself (fixtures/local-llm.mjs), Pi's agent
// loop on a task, a second model chosen with /local, and its context size, changed there, which loads it again.
// No request leaves the page's origin.
// Usage: [DOLLY_BROWSER=chromium|firefox] node demos/local-llm/test/local-llm-browser.mjs
import assert from 'node:assert/strict';
import {browsers} from '../../browsers.mjs';
import {delay,demoTest,recoveryPrompt} from '../../browser.mjs';

if(!process.env.DISPLAY){console.log('local-llm: skipped: needs a GPU window on DISPLAY');process.exit(77);}

// The recommended model, and the one taken next.
const model='qwen3.5-2b',second='lfm3',secondName='LFM3-1.7B';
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
  // Moves the selector's arrow to the row holding text, then takes it.
  const choose=async row=>{
    for(let moves=0;!(await text()).split('\n').some(line=>line.includes('→') && line.includes(row));moves++) {
      assert.ok(moves<24,`no row ${row}:\n${await text()}`);
      await page.keyboard.press('ArrowDown');await delay(150);
    }
    await page.keyboard.press('Enter');
  };
  const working=/[\u2800-\u28ff] Working /; // Pi's own line, with its turning sign: an answer may have the word
  // A turn is over when Pi worked and then shows no work for a while.
  const finished=async()=>{
    await until(working,'working model',60_000);
    for(let quiet=0,end=Date.now()+300_000;quiet<4;await delay(500)) {
      // The model may show the file with show_html, which waits until the user closes its
      // popup (round 11f: the turn waited ten minutes): the user closes it.
      await page.locator('#html-popup').getByRole('button',{name:'Close'}).click({timeout:100}).catch(()=>{});
      quiet=working.test(await text().catch(()=>'\u2800 Working '))?0:quiet+1;
      assert.ok(Date.now()<end,`the turn did not end:\n${await text().catch(()=>'')}`);
    }
  };
  // The first minute: nothing is downloaded before the choice.
  await until(/Choose a model/,'choice of models');
  assert.deepEqual(requests.filter(url=>url.includes(model)),[],'a model was downloaded before it was chosen');
  assert.match(await text(),/→ Qwen3\.5-2B .*recommended/);
  await page.locator('#keyboard').focus();
  await page.keyboard.press('Enter');
  await until(/Downloading Qwen3\.5-2B: \d+ of 1396 MB/,'progress');
  await until(/Qwen3\.5-2B is ready/,'model on the card',300_000);
  await page.keyboard.press('Enter');
  await finished();
  // The end of the answer: a 2B model's may be longer than the screen, and the question above it then.
  assert.match(await text(),/(shell|program|file|command)/i,'the first example is answered');
  await page.keyboard.press('Control+d');
  await terminal.prompt(recoveryPrompt);

  if(browser==='chromium') {
    await run('dolly-llama --check');
    await run(`for name in local-llm agent-proof; do curl -fsS ${server.origin}/fixture/$name.mjs -o /tmp/$name.mjs || exit 1; done`);
    // Answers, a tool call and its result, the evaluated prompt reused, a cancel and a restart.
    await run(`janis /tmp/local-llm.mjs ${model}`);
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
    const turn=async words=>{await type(words);await finished();};
    await run('clear');
    const pi=terminal.start('pi');
    await until(/Qwen3\.5-2B is ready/,'examples');
    await choose('Write my own');await delay(500);
    await type('/local');
    await until(/Models that run on your graphics card/,'/local');
    assert.match(await text(),/Qwen3\.5-2B +in use/);
    await choose(secondName);
    await until(new RegExp(`${secondName} is ready`),'second model',300_000);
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
    // Its context size, chosen in /local: Pi's window follows, and the next prompt ends the
    // loaded engine and loads the model with it.
    await type('/local');await until(/Models that run on your graphics card/,'/local');
    await choose(`Context of ${secondName}`);await until(/can keep in mind/,'context sizes');
    await choose('16k tokens');
    await until(/\/16k/,'context in the footer');
    await turn('Say hi.');
    await page.keyboard.press('Control+d');
    assert.equal(await pi.done,0);
    await run(`amy installed | grep -q "^${second} "`);
    await run(`grep -q '"contextWindow": 16384' /home/dolly/.pi/agent/models.json && grep -q 'n_ctx *= 16384' /home/dolly/.cache/dolly-llm/engine.log`);
  }
  assert.deepEqual(requests.filter(url=>new URL(url).origin!==server.origin),[],'Local models attempted external network access');
  assert.deepEqual(errors,[]);
});
