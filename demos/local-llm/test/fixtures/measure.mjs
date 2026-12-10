// Runs in Janis inside Dolly: one model on the GPU at Pi's context size, downloaded first as /local
// does if it is not installed. Measures the download, its load, a long prompt, a generation and a
// tool call, with /proc/memory after the download and while it is loaded and the buffer sizes
// llama.cpp logged, and writes them to /workspace/measure.json.
import {readFileSync,writeFileSync} from 'node:fs';
import {LocalLlama} from '/usr/lib/dolly-llm/client.mjs';
import {download,models} from '/usr/lib/dolly-llm/model.mjs';
const find=()=>models().find(entry=>entry.id===process.argv[2]);
let model=find();
let ready='';
const engine=new LocalLlama(text=>{ready=text;});
const bash={type:'function',function:{name:'bash',description:'Run a shell command',
  parameters:{type:'object',properties:{command:{type:'string'}},required:['command'],additionalProperties:false}}};
async function complete(request) {
  const body=JSON.stringify({stream:true,temperature:0,...request});
  const reader=engine.respond(model,model.pi.contextWindow,{body}).body.getReader();
  const decoder=new TextDecoder(),result={content:'',calls:[]};
  for(let text='';;) {
    const {done,value}=await reader.read();if(done)break;
    text+=decoder.decode(value,{stream:true});
    for(let at;(at=text.indexOf('\n\n'))!==-1;text=text.slice(at+2)) {
      if(text.slice(6,at)==='[DONE]')continue;
      const event=JSON.parse(text.slice(6,at)),choice=event.choices?.[0];
      if(event.error)result.error=event.error.message;
      if(event.timings)result.timings=event.timings;
      if(choice?.finish_reason)result.finish=choice.finish_reason;
      result.content+=choice?.delta.content??'';
      for(const call of choice?.delta.tool_calls??[]) {
        const entry=result.calls[call.index]??={name:'',arguments:''};
        entry.name+=call.function.name??'';entry.arguments+=call.function.arguments??'';
      }
    }
  }
  return result;
}
const user=content=>({role:'user',content});
const result={model:model.id,bytes:model.bytes};
try {
  if(!model.installed) {
    const started=Date.now();
    await download(model,text=>console.log(text));
    result.downloadSeconds=(Date.now()-started)/1000;
    result.downloadMemory=readFileSync('/proc/memory','utf8');
    model=find();
  }
  const started=Date.now();
  await engine.load(model,model.pi.contextWindow);
  result.loadSeconds=(Date.now()-started)/1000;
  result.ready=ready;
  result.memory=readFileSync('/proc/memory','utf8');
  // About 3,600 tokens of prompt, then one short answer.
  const lines=Array.from({length:300},(_,index)=>`Record ${index+1}: the lighthouse keeper logged wind, tide and ships.`).join('\n');
  const long=await complete({messages:[user(`${lines}\n\nHow many records are there? Answer with the number only.`)],max_tokens:16});
  result.prompt={tokens:long.timings?.prompt_n,ms:long.timings?.prompt_ms,answer:long.content.trim().slice(0,80),error:long.error};
  const story=await complete({messages:[user('Write a story of about 300 words about a lighthouse keeper.')],max_tokens:256});
  result.generation={tokens:story.timings?.predicted_n,ms:story.timings?.predicted_ms,perSecond:story.timings?.predicted_per_second,error:story.error};
  const turn=[user('List the files in /workspace with the bash tool.')];
  const listing=await complete({messages:turn,tools:[bash],tool_choice:'required',max_tokens:128});
  result.toolCall=listing.finish==='tool_calls' && listing.calls[0]?.name==='bash' && Boolean(JSON.parse(listing.calls[0].arguments||'{}').command);
  if(result.toolCall) {
    turn.push({role:'assistant',content:null,tool_calls:[{id:'call_1',type:'function',function:listing.calls[0]}]},
      {role:'tool',tool_call_id:'call_1',content:'proof-marker.txt\n'});
    const told=await complete({messages:turn,tools:[bash],max_tokens:128});
    result.toolResult=/proof-marker/.test(told.content);
  } else result.toolError=JSON.stringify(listing).slice(0,400);
} catch(error) {result.error=String(error.message??error);}
finally {engine.stop();}
try {result.log=readFileSync('/home/dolly/.cache/dolly-llm/engine.log','utf8').split('\n')
  .filter(line=>/buffer size|n_ctx *=|flash_attn|out of|failed|Dolly WebGPU/.test(line)).slice(-24);} catch {}
writeFileSync('/workspace/measure.json',JSON.stringify(result,null,2)+'\n');
console.log(result.error?`MEASURE-FAILED ${result.error}`:`MEASURE-OK ${result.loadSeconds} s`);
