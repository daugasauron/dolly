// Measures the local models on this machine's GPU, one at a time in a fresh Chrome: amy install
// in pi-local, then fixtures/measure.mjs (load, prompt and generation rates, a tool call, memory)
// and Pi's agent task (fixtures/agent-proof.mjs), with nvidia-smi's memory sampled throughout.
// Opt-in, not a suite test: it installs GBs and needs a GPU window.
//   DISPLAY=:N node demos/local-llm/test/measure-models.mjs ID...
// DOLLY_LLM_F16=1 starts Chrome with shader-f16 on NVIDIA; DOLLY_LLM_AGENT=0 skips Pi's task.
// DOLLY_LLM_CURL=1 brings the GGUF staged in .cache with curl instead of amy install: a model
// measured before (or without) its package is built.
// Each model's row is appended to build/llm-proof/models.jsonl.
import {spawn} from 'node:child_process';
import {createReadStream,readFileSync} from 'node:fs';
import {appendFile,mkdir,readFile,stat} from 'node:fs/promises';
import {chromium} from 'playwright-core';
import {routeAttributes} from '../../../test/browser.mjs';
import {startBrowserServer} from '../../../test/browser-server.mjs';
import {acceptDownload} from '../../browser.mjs';

const ids=process.argv.slice(2);
if(!process.env.DISPLAY || !ids.length){console.log('usage: DISPLAY=:N node demos/local-llm/test/measure-models.mjs ID...');process.exit(2);}
const root=new URL('../../../',import.meta.url).pathname,output=new URL('../../../build/llm-proof/',import.meta.url);
await mkdir(output,{recursive:true});
const f16=process.env.DOLLY_LLM_F16==='1',agent=process.env.DOLLY_LLM_AGENT!=='0';
const task='List the files in /workspace, write hello.c that prints the numbers 1 to 5, compile it with cc -o hello hello.c, run ./hello and tell me its output.';

// nvidia-smi's used memory of the whole card, every 250 ms; peak is the highest since the last mark().
const smi=spawn('nvidia-smi',['--query-gpu=memory.used','--format=csv,noheader,nounits','-lms','250'],{stdio:['ignore','pipe','ignore']});
let used=0,peak=0;
smi.stdout.on('data',bytes=>{for(const line of String(bytes).trim().split('\n')){used=Number(line)||used;peak=Math.max(peak,used);}});
const mark=()=>{peak=used;return used;};
await new Promise(resolve=>setTimeout(resolve,1000));

const curl=process.env.DOLLY_LLM_CURL==='1';
const cached=id=>`${root}.cache/${id}-${JSON.parse(readFileSync(`${root}demos/local-llm/models/${id}.json`,'utf8')).source.sha256}.gguf`;
const site=await startBrowserServer(root,'pi-local',{responseHeaders:{'content-security-policy':"connect-src 'self'"},
  async handle(request,response,path,headers) {
    const id=/^\/fixture\/llm\/([a-z0-9.-]+)\.gguf$/.exec(path)?.[1];
    if(!curl || !ids.includes(id))return false;
    response.writeHead(200,{...headers,'content-type':'application/octet-stream','content-length':(await stat(cached(id))).size});
    if(request.method==='HEAD')response.end();else createReadStream(cached(id)).pipe(response);
    return true;
  }});
const policy={maxRequests:64,rules:[{origin:site.origin,pathPrefix:'/fixture/llm/',methods:['GET'],timeoutMilliseconds:1800000}]};
try {
  for(const id of ids) {
    const row={id,shaders:f16?'f16 asked':'as the adapter gives',date:new Date().toISOString(),idleMiB:mark()};
    const browser=await chromium.launch({channel:'chrome',headless:false,args:['--no-sandbox','--ozone-platform=x11','--enable-unsafe-webgpu',
      '--use-angle=vulkan','--enable-features=Vulkan',...f16?['--enable-dawn-features=vulkan_enable_f16_on_nvidia']:[]]});
    try {
      const context=await browser.newContext({acceptDownloads:true,viewport:{width:1280,height:840}});
      const page=await context.newPage();
      if(curl)await routeAttributes(page,{policy});
      const text=()=>page.evaluate(()=>__dolly.visibleTerminalText());
      const submit=command=>page.evaluate(command=>__dolly.submit(command),command);
      const until=async(pattern,label,timeout=240000)=>{
        for(const end=Date.now()+timeout;;await page.waitForTimeout(500)) {
          if(pattern.test(await text().catch(()=>'')))return;
          if(Date.now()>end)throw Error(`no ${label}:\n${await text().catch(()=>'')}`);
        }
      };
      await page.goto(`${site.origin}/pi-local/`);
      await page.waitForFunction(()=>['ready','failed'].includes(document.documentElement.dataset.dollyStatus),null,{timeout:240000});
      await until(/\/local chooses/,'Pi');
      await page.waitForTimeout(2000);
      await page.locator('#keyboard').focus();await page.keyboard.press('Control+d');
      await until(/dolly:[^\n]*\$\s*$/,'shell');await page.waitForTimeout(300);
      const put=async(name,path)=>{
        const upload=submit(`upload ${path}`);
        await page.waitForSelector('#file-upload[open]');
        await page.locator('#file-upload input').setInputFiles(new URL(`./fixtures/${name}`,import.meta.url).pathname);
        if(await upload!==0)throw Error(`upload ${name} failed`);
        await page.waitForTimeout(200);
      };
      await put('measure.mjs','/workspace/measure.mjs');await put('agent-proof.mjs','/tmp/agent-proof.mjs');
      row.pageMiB=mark();
      let started=Date.now();
      row.installStatus=await submit(curl?`curl -fsS ${site.origin}/fixture/llm/${id}.gguf -o /usr/share/dolly/llm/${id}.gguf`:`amy install ${id}`);
      row.installedBy=curl?"curl":"amy";
      row.installSeconds=(Date.now()-started)/1000;
      console.log(id,'installed',row.installStatus,row.installSeconds,'s');
      if(row.installStatus!==0)throw Error(`amy install ${id}:\n${await text()}`);
      mark();
      row.measureStatus=await submit(`janis /workspace/measure.mjs ${id}`);
      row.measurePeakMiB=peak;
      const downloading=submit('download /workspace/measure.json'),file=await acceptDownload(page,()=>downloading);
      const path=new URL(`${id}${f16?'-f16':''}-measure.json`,output).pathname;
      await file.saveAs(path);await downloading;await page.waitForTimeout(200);
      row.measure=JSON.parse(await readFile(path,'utf8'));
      console.log(id,'measured',row.measureStatus,JSON.stringify({load:row.measure.loadSeconds,prompt:row.measure.prompt,generation:row.measure.generation,
        tool:row.measure.toolCall,result:row.measure.toolResult,error:row.measure.error,gpuMiB:row.measurePeakMiB-row.idleMiB}));
      if(agent && !row.measure.error) {
        mark();row.agent=[];
        for(let attempt=1;attempt<=3;attempt++) {
          started=Date.now();
          await submit(`timeout 900 pi --provider webgpu --model ${id} --mode json -p '${task}' > /tmp/agent.jsonl`);
          const status=await submit('janis /tmp/agent-proof.mjs /tmp/agent.jsonl');
          const line=(await text()).match(/AGENT-PROOF-\S+.*/)?.[0]??'';
          row.agent.push({status,seconds:(Date.now()-started)/1000,line:line.slice(0,200)});
          console.log(id,'agent attempt',attempt,status,line.slice(0,160));
          await submit('rm -f /workspace/hello /workspace/hello.c /workspace/a.out');
          if(status===0)break;
        }
        row.agentPeakMiB=peak;
      }
    } catch(error) {row.error=String(error.message??error).slice(0,2000);console.log(id,'error',row.error);}
    finally {await browser.close();}
    await appendFile(new URL('models.jsonl',output),JSON.stringify(row)+'\n');
  }
} finally {await site.close();smi.kill();}
