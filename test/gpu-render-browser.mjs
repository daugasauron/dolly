import assert from "node:assert/strict";
import {chromium} from "playwright-core";
import {launchInstalledFirefox,routeAttributes,workbench} from "./browser.mjs";
import {gpuAdapterMocks,startBrowserServer} from "./browser-server.mjs";

const browserName=process.argv[2]??"chromium";
const compression=process.argv[3]??"auto";
assert.ok(["chromium","firefox"].includes(browserName));
assert.ok(["auto","uncompressed"].includes(compression));
const server=await startBrowserServer(new URL('..',import.meta.url).pathname,'system',
  {sourceOverrides:new Map(compression==='uncompressed'?[await gpuAdapterMocks('gpu-no-bc.mjs')]:[]),
   fixtures:{'gpu-render.c':'test/fixtures/gpu-render.c','gpu-offscreen.c':'test/fixtures/gpu-offscreen.c',
     'gpu-import.c':'test/fixtures/gpu-import.c','gpu-explicit.c':'test/fixtures/gpu-explicit.c',
     'gpu-many.c':'test/fixtures/gpu-many.c','gpu-present.c':'test/fixtures/gpu-present.c'}});
let browser,deadline;
try {
  browser=browserName==='firefox'
    ? await launchInstalledFirefox()
    : await chromium.launch({channel:'chrome',headless:false,
    args:['--no-sandbox','--ozone-platform=x11','--enable-unsafe-webgpu','--use-angle=vulkan','--enable-features=Vulkan,VulkanFromANGLE']});
  deadline=setTimeout(()=>void browser.close(),180000);
  const page=await browser.newPage(),errors=[];
  page.on('pageerror',error=>errors.push(error.message));
  await routeAttributes(page,{policy:{rules:[{origin:server.origin,pathPrefix:'/fixture/',methods:['GET']}]}});
  // system with gpu@0: an image that declares the module.
  const image=await workbench(['gpu'],['libdolly-gpu']);
  await image.setup(page);
  // The page's GPU Worker from a wrapper whose device the test can lose (gpu-lost-worker.mjs).
  await page.addInitScript(()=>{
    if(!location.protocol.startsWith('http'))return;
    const PageWorker=Worker;
    globalThis.Worker=class extends PageWorker {
      constructor(url,options) {
        const gpu=String(url).endsWith('/host/gpu/worker.mjs');
        super(gpu?new URL('/test/fixtures/gpu-lost-worker.mjs',location.href):url,options);
        if(gpu)globalThis.gpuProvider=this;
      }
    };
    // The canvas's coming into view and going out of it, which the test can hold back and give to the page at once.
    globalThis.IntersectionObserver=class extends IntersectionObserver {
      constructor(hear,options) {
        const held=[];
        super(changes=>{held.push(...changes);if(!globalThis.gpuView.holds)hear(held.splice(0));},options);
        globalThis.gpuView={holds:false,held,release(){this.holds=false;hear(held.splice(0));}};
      }
    };
  });
  await page.goto(server.origin+image.path);
  // The page builds the image first: 30 seconds were too few beside a catalog build (2026-11-17).
  await page.waitForFunction(()=>['ready','failed'].includes(document.documentElement.dataset.dollyStatus),null,{timeout:180_000});
  assert.equal(await page.evaluate(()=>document.documentElement.dataset.dollyStatus),'ready',
    await page.locator('#bootstrap-log').textContent());
  await page.evaluate(()=>__dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/,'shell'));
  const submit=command=>page.evaluate(text=>__dolly.submit(text),command);
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/gpu-render.c -o /tmp/gpu-render.c`),0);
  assert.equal(await submit('cc /tmp/gpu-render.c -ldolly-gpu -o /tmp/gpu-render'),0,
    await page.evaluate(()=>__dolly.visibleTerminalText()));
  for(let run=0;run<2;run++) {
    const status=await submit('/tmp/gpu-render');
    assert.equal(status,0,JSON.stringify(await page.evaluate(()=>__dolly.gpu)));
    await page.evaluate(()=>__dolly.waitForInteractiveTerminal(/GPU texture\/depth\/indexed rendering PASS/,'GPU render result'));
    const terminal=await page.evaluate(()=>__dolly.visibleTerminalText());
    assert.match(terminal,/GPU texture\/depth\/indexed rendering PASS/);
    if(run===0)console.log(terminal.match(/GPU BC texture checks: [^\n]*/)?.[0]);
  }
  // An offscreen surface: its frame read back to the program, in its quota (gpu-offscreen.c).
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/gpu-offscreen.c -o /tmp/gpu-offscreen.c`),0);
  assert.equal(await submit('cc /tmp/gpu-offscreen.c -ldolly-gpu -o /tmp/gpu-offscreen && /tmp/gpu-offscreen'),0,
    await page.evaluate(()=>__dolly.visibleTerminalText()));
  assert.match(await page.evaluate(()=>__dolly.visibleTerminalText()),/GPU offscreen surface PASS/);
  // Twelve programs draw at once (gpu-many.c).
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/gpu-many.c -o /tmp/gpu-many.c`),0);
  assert.equal(await submit('cc /tmp/gpu-many.c -ldolly-gpu -o /tmp/gpu-many && /tmp/gpu-many'),0,
    await page.evaluate(()=>__dolly.visibleTerminalText()));
  // The explicit records (gpu-explicit.c).
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/gpu-explicit.c -o /tmp/gpu-explicit.c`),0);
  assert.equal(await submit('cc /tmp/gpu-explicit.c -ldolly-gpu -o /tmp/gpu-explicit && /tmp/gpu-explicit'),0,
    await page.evaluate(()=>__dolly.visibleTerminalText()));
  assert.match(await page.evaluate(()=>__dolly.visibleTerminalText()),/GPU explicit records PASS/);
  // A buffer one process imports from another (IMPORT, gpu-import.c): read back, a forged and a
  // stale handle refused, 64 imports a scope; its bytes the page's until the last holder ends.
  // (A handle of a lost device: below, with the device lost.)
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/gpu-import.c -o /tmp/gpu-import.c`),0);
  assert.equal(await submit('cc /tmp/gpu-import.c -ldolly-gpu -o /tmp/gpu-import && rm -f /tmp/gpu-import.done'),0);
  const allocated=()=>page.evaluate(()=>__dolly.gpu.stats?.allocatedBytes);
  assert.equal(await submit('/tmp/gpu-offscreen'),0);
  const before=await allocated();
  const terminal=()=>page.evaluate(()=>__dolly.visibleTerminalText());
  assert.equal(await submit('/tmp/gpu-import produce > /tmp/handle &'),0);
  assert.equal(await submit('until test -s /tmp/handle; do sleep 0.1; done; /tmp/gpu-import consume $(cat /tmp/handle)'),0,await terminal());
  assert.equal(await submit('touch /tmp/gpu-import.done; wait'),0);
  assert.equal(await submit('/tmp/gpu-import stale $(cat /tmp/handle)'),0,await terminal());
  assert.match(await terminal(),/GPU import PASS[\s\S]*GPU import stale PASS/);
  assert.equal(await submit('/tmp/gpu-offscreen'),0);
  assert.equal(await allocated(),before,'the imported buffer\'s bytes were not returned');
  // While the page does not display the canvas (as an embedding may hide Dolly's element) no frame of
  // a presenting program goes to it, as Firefox's parent process keeps every frame presented to a
  // canvas its compositor does not show (300 MB a second), and the program's frames go on. Displayed
  // again, the canvas is presented frames again.
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/gpu-present.c -o /tmp/gpu-present.c`),0);
  assert.equal(await submit('cc -O2 /tmp/gpu-present.c -ldolly-gpu -o /tmp/gpu-present'),0);
  const presents=()=>page.evaluate(()=>__dolly.gpu.stats.presents);
  const presenting=async from=>page.waitForFunction(from=>__dolly.gpu.stats.presents>from+30,from,{timeout:20_000});
  let presentedFrom=await presents();
  await page.evaluate(()=>{globalThis.gpuPresentStatus=null;void __dolly.submit('/tmp/gpu-present').then(status=>{globalThis.gpuPresentStatus=status;});});
  await presenting(presentedFrom);
  // Each way of hiding: the style given to the canvas, or to its box.
  for(const [which,style] of [['canvas',{display:'none'}],['canvas',{visibility:'hidden'}],['canvas',{opacity:'0'}],
    ['box',{width:'0px',height:'0px'}]]) {
    const restyle=hidden=>page.evaluate(([which,style,hidden])=>{
      const canvas=document.querySelector('#gpu-display');
      for(const [property,value] of Object.entries(style)) (which==='box'?canvas.parentElement:canvas).style[property]=hidden?value:'';
    },[which,style,hidden]);
    await restyle(true);
    // 30 frames in a row with no present: the Worker has stopped presenting to the hidden canvas.
    await page.waitForFunction(()=>{
      const {frames,presents}=__dolly.gpu.stats;
      if(presents!==globalThis.lastPresents)Object.assign(globalThis,{lastPresents:presents,framesThen:frames});
      return frames-globalThis.framesThen>=30;
    },null,{timeout:20_000}).catch(()=>assert.fail(`${which} ${JSON.stringify(style)}: presents went on`));
    presentedFrom=await presents();
    await restyle(false);
    await presenting(presentedFrom);
  }
  // Hidden and displayed again before the page hears of either, as on a busy one: presents go on.
  for(const [heard,display] of ['none',''].entries()) {
    await page.evaluate(display=>{gpuView.holds=true;document.querySelector('#gpu-display').style.display=display;},display);
    await page.waitForFunction(heard=>gpuView.held.length>heard,heard,{timeout:20_000});
  }
  await page.evaluate(()=>gpuView.release());
  await presenting(await presents());
  await page.keyboard.press('Control+c');
  await page.waitForFunction(()=>globalThis.gpuPresentStatus!==null);
  assert.equal(await page.evaluate(()=>globalThis.gpuPresentStatus),130);
  // Shown (SHOW), it covers the display's box exactly, through a resize; interrupted while shown,
  // the page shows the display again.
  await page.evaluate(()=>{globalThis.gpuShowStatus=null;void __dolly.submit('/tmp/gpu-offscreen --hold').then(status=>{globalThis.gpuShowStatus=status;});});
  for(let tried=0;!(await page.evaluate(()=>__dolly.visibleTerminalText())).includes('GPU_OFFSCREEN_SHOWN');tried++) {
    assert.ok(tried<300,'gpu-offscreen --hold was never shown');
    await new Promise(resolve=>setTimeout(resolve,100));
  }
  const boxes=()=>page.evaluate(()=>[document.querySelector('#gpu-display').parentElement,document.querySelector('#display')]
    .map(element=>({hidden:element.hidden,...JSON.parse(JSON.stringify(element.getBoundingClientRect()))})));
  await page.waitForFunction(()=>!document.querySelector('#gpu-display').parentElement.hidden,null,{timeout:10_000});
  for(const viewport of [null,{width:900,height:700}]) {
    if(viewport) await page.setViewportSize(viewport);
    await new Promise(resolve=>setTimeout(resolve,500));
    const [shown,display]=await boxes();
    for(const side of ['x','y','width','height'])
      assert.ok(Math.abs(shown[side]-display[side])<1,`shown ${JSON.stringify(shown)} over ${JSON.stringify(display)}`);
  }
  await page.keyboard.press('Control+c');
  await page.waitForFunction(()=>globalThis.gpuShowStatus!==null);
  assert.equal(await page.evaluate(()=>globalThis.gpuShowStatus),130);
  await page.waitForFunction(()=>document.querySelector('#gpu-display').parentElement.hidden,null,{timeout:10_000});
  // The one frame a program drew, done before it asked for SHOW, is shown though no other follows.
  assert.equal(await submit('clear'),0);
  await page.evaluate(()=>{globalThis.gpuOnceStatus=null;void __dolly.submit('/tmp/gpu-offscreen --once').then(status=>{globalThis.gpuOnceStatus=status;});});
  await page.waitForFunction(async()=>(await __dolly.visibleTerminalText()).includes('GPU_OFFSCREEN_SHOWN'),null,{timeout:30_000});
  await page.waitForFunction(()=>!document.querySelector('#gpu-display').parentElement.hidden,null,{timeout:10_000})
    .catch(()=>assert.fail('the frame drawn before SHOW was never shown'));
  const middle=async()=>{
    const png=(await page.locator('#gpu-display').screenshot()).toString('base64');
    return page.evaluate(async png=>{
      const image=new Image();
      image.src=`data:image/png;base64,${png}`;
      await image.decode();
      const context=Object.assign(document.createElement('canvas'),{width:image.width,height:image.height}).getContext('2d');
      context.drawImage(image,0,0);
      return [...context.getImageData(image.width>>1,image.height>>1,1,1).data].join();
    },png);
  };
  let colour;
  for(const deadline=Date.now()+10_000;(colour=await middle())!=='255,0,0,255';await new Promise(resolve=>setTimeout(resolve,100)))
    assert.ok(Date.now()<deadline,`the frame drawn before SHOW: ${colour}`);
  await page.keyboard.press('Control+c');
  await page.waitForFunction(()=>globalThis.gpuOnceStatus!==null);
  assert.equal(await page.evaluate(()=>globalThis.gpuOnceStatus),130);
  // A buffer shared from the device about to be lost: a handle of the old device, refused on the new.
  assert.equal(await submit('rm -f /tmp/gpu-import.done; /tmp/gpu-import produce > /tmp/handle & echo $! > /tmp/producer'),0);
  assert.equal(await submit('until test -s /tmp/handle; do sleep 0.1; done'),0);
  await page.evaluate(()=>{globalThis.gpuHoldStatus=null;void __dolly.submit('/tmp/gpu-render --hold').then(status=>{globalThis.gpuHoldStatus=status;});});
  let held=false;
  for(let i=0;i<100;i++) {
    if((await page.evaluate(()=>__dolly.visibleTerminalText())).includes('GPU_RENDER_HOLD')){held=true;break;}
    await new Promise(resolve=>setTimeout(resolve,100));
  }
  assert.ok(held,'Guest never reached the held render state');
  // The device lost under the held program (destroyed, as at a GPU process's restart): said once
  // and no more as its scope ends, and the next program draws on a new device. (gpu-render's own
  // invalid records are told as ever.)
  const notices=[];
  page.on('console',message=>{if(/^Dolly GPU: .*lost/.test(message.text()))notices.push(message.text());});
  await page.evaluate(()=>gpuProvider.postMessage({type:'test-lose'}));
  for(let tried=0;!notices.length;tried++) {
    assert.ok(tried<100,'the lost device was never said');
    await new Promise(resolve=>setTimeout(resolve,100));
  }
  await page.keyboard.press('Control+c');
  await page.waitForFunction(()=>globalThis.gpuHoldStatus!==null);
  assert.equal(await page.evaluate(()=>globalThis.gpuHoldStatus),130);
  assert.equal(await submit('/tmp/gpu-import stale $(cat /tmp/handle)'),0,await terminal());
  assert.equal(await submit('touch /tmp/gpu-import.done; wait $(cat /tmp/producer)'),0,'the producer did not outlive the lost device');
  assert.equal(await submit('/tmp/gpu-render'),0,await page.evaluate(()=>__dolly.visibleTerminalText()));
  assert.equal(notices.length,1,notices.join('\n'));
  assert.match(notices[0],/GPU device lost/);
  const lost=await page.evaluate(async()=>{
    const {gpuDeviceLostProof}=await import('/test/fixtures/gpu-boundary.mjs');return gpuDeviceLostProof();
  });
  const boundary=await page.evaluate(async()=>{
    const {gpuBoundaryProof}=await import('/test/fixtures/gpu-boundary.mjs');return gpuBoundaryProof();
  });
  const retirement=await page.evaluate(async()=>{
    const {gpuRetirementProof}=await import('/test/fixtures/gpu-boundary.mjs');return gpuRetirementProof();
  });
  const submission=await page.evaluate(async()=>{
    const {gpuSubmissionProof}=await import('/test/fixtures/gpu-boundary.mjs');return gpuSubmissionProof();
  });
  const surfaceFrames=await page.evaluate(async()=>{
    const {gpuSurfaceFrameProof}=await import('/test/fixtures/gpu-boundary.mjs');return gpuSurfaceFrameProof();
  });
  const programsBeside=await page.evaluate(async()=>{
    const {gpuProgramsBesideProof}=await import('/test/fixtures/gpu-boundary.mjs');return gpuProgramsBesideProof();
  });
  const shaderFeatures=await page.evaluate(async()=>{
    const {gpuShaderFeaturesProof}=await import('/test/fixtures/gpu-boundary.mjs');return gpuShaderFeaturesProof();
  });
  const manyPrograms=await page.evaluate(async()=>{
    const {gpuManyProgramsProof}=await import('/test/fixtures/gpu-boundary.mjs');return gpuManyProgramsProof();
  });
  assert.deepEqual(errors,[]);
  assert.equal(await submit('echo GPU_SHELL_RECOVERY > /tmp/gpu-recovery && cat /tmp/gpu-recovery'),0);
  const adapter=await page.evaluate(()=>__dolly.gpu.adapter);
  assert.equal(await page.evaluate(()=>__dolly.gpu.isFallbackAdapter),false);
  console.log(JSON.stringify({browser:browser.version(),adapter,compression,guestCompiled:true,freshProcesses:3,interruptRecovery:true,textureDepthIndexed:true,lost,boundary,retirement,submission,surfaceFrames,programsBeside,shaderFeatures,manyPrograms}));
} finally {
  clearTimeout(deadline);await browser?.close();await server.close();
}
