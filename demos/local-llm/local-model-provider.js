// Pi's local provider and its /local command. A model is a description under
// /usr/share/dolly/llm; requests go through Pi's own OpenAI chat-completions adapter to
// dolly-llama, which answers in llama-server's dialect over its pipes. A user's changes
// are Pi's modelOverrides in ~/.pi/agent/models.json.
import {execFile,spawn} from 'node:child_process';
import {readdirSync,readFileSync,writeFileSync} from 'node:fs';
import {streamSimple} from '@earendil-works/pi-ai';
import {getAgentDir} from '@earendil-works/pi-coding-agent';
import {LocalLlama,checkGpu} from '/usr/lib/dolly-llm/client.mjs';
import {download,models} from '/usr/lib/dolly-llm/model.mjs';

const provider='webgpu',folder='/usr/lib/dolly-llm';
const gigabytes=bytes=>`${(bytes/1e9).toFixed(1)} GB`,megabytes=bytes=>(bytes/1e6).toFixed(0);
const thousands=tokens=>`${Math.round(tokens/1024)}k`;
// A model with no package is downloaded from its publisher's repository; the licence texts are here.
const source=model=>new URL(model.source.url).host,licences=`${folder}/licenses`;
// llama-server's dialect, as Pi's llama.cpp provider declares it.
const dialect={supportsStore:false,supportsDeveloperRole:false,supportsReasoningEffort:false,supportsUsageInStreaming:true,
  supportsStrictMode:false,maxTokensField:'max_tokens',thinkingFormat:'qwen-chat-template'};
const onOrOff={off:'off',minimal:null,low:null,medium:'medium',high:null,xhigh:null};
// What /local offers first, a word on each model, and the graphics memory measured at each context size.
const choices=JSON.parse(readFileSync(`${folder}/choices.json`,'utf8'));
// The limits that follow from a context size: an answer may take a quarter of it, a file's length;
// Pi summarizes the conversation when that much is no longer free, and keeps the newest three eighths.
const answerOf=context=>Math.min(8192,context/4);
const limitsOf=context=>({contextWindow:context,maxTokens:answerOf(context)});
const compactionOf=context=>({reserveTokens:answerOf(context),keepRecentTokens:context*3/8});
// GB of graphics memory with a context of that size, or of the description's 16,384 tokens where only that was measured.
const memoryOf=(model,shaders,context)=>choices.memory[model.id]?.[shaders]?.[context]??(context===16384?model.gpu[shaders]:undefined);
const piModels=()=>models().map(model=>({id:model.id,name:`${model.name} · local GPU`,input:['text'],
  cost:{input:0,output:0,cacheRead:0,cacheWrite:0},compat:dialect,...(model.pi.reasoning && {thinkingLevelMap:onOrOff}),...model.pi,...limitsOf(choices.context)}));
// What /local can change besides the context: the request fields dolly-llama implements, and the longest answer.
const parameters=['temperature','top_p','top_k','min_p','repeat_last_n','repeat_penalty','presence_penalty','frequency_penalty','seed','maxTokens'];
const limits=new Set(['maxTokens']);
// A small model answers from its prompt: a session that starts on a local model is told this
// machine's facts and the commands on PATH in place of the general guidance, and the short skills in
// place of the long `dolly`. All hold for the session: Qwen's template refuses a later system message.
const guidance=readFileSync(`${folder}/SYSTEM.md`,'utf8');
const commands=()=>[...new Set(process.env.PATH.split(':').flatMap(directory=>{try{return readdirSync(directory);}catch{return [];}}))].sort().join(', ');
// What a newcomer can try; each worked with the recommended model.
const examples=['What can I do with this computer?','Make a dinner plan for the week and show it to me as a page.',
  'Write a C program that prints the squares of 1 to 20, and run it.','Write a short story into a file and count its words.'];
// What Linux calls by another name, for a model that tries that one.
const instead={gcc:'cc',clang:'cc','g++':'c++','clang++':'c++',node:'janis',python3:'amy install python first',pip3:'amy install python first'};
const ownWords='Write my own';
// Whether the card has that many GB free. WebGPU does not say: they are asked for and given back, and no more than 6.
const room=gb=>new Promise(resolve=>execFile('gpu-room',[String(Math.ceil(Math.min(gb,6)*1e9/2**20))],error=>resolve(error?.code!==1)));
const noCard='This browser gives this page no graphics card (WebGPU), so no model can run here. Try a current Chrome or Edge on a computer with a graphics card.';

export default function(pi) {
  let ui;
  // Pi loads its extensions again for each new or resumed session; the engine stays, with
  // the model on the GPU and the prompt it has evaluated, until Pi quits.
  const engine=globalThis.dollyLocalEngine??=new LocalLlama();
  const local=ctx=>ctx.model?.provider===provider;
  const describe=ctx=>local(ctx) && models().find(model=>model.id===ctx.model.id);
  engine.progress=text=>ui?.setStatus('local-model',text);
  // Above the editor until the first prompt or /local.
  const hint=lines=>ui?.setWidget('local-model',lines);
  // The commands named to this session's local model; false when it started on another model.
  let localCommands;
  pi.on('resources_discover',()=>({skillPaths:[`${folder}/skills`]}));
  pi.on('session_start',(event,ctx)=>{
    ui=ctx.ui;localCommands=undefined;
    if(ctx.mode!=='tui' || !local(ctx))return hint(['/local chooses a model that runs on this computer\'s graphics card.']);
    // For somebody who has never seen Dolly or Pi, in place of dolly-tools' header and note.
    ui.setHeader((_tui,theme)=>({invalidate(){},render:width=>[theme.bold(theme.fg('accent','AI ON YOUR OWN COMPUTER')),
      ...['The model runs on your graphics card and works on a small computer in this tab.','What you write is not sent anywhere.'].map(line=>theme.fg('muted',line))]
      .flatMap(line=>width<80?line.match(new RegExp(`.{1,${Math.max(20,width-4)}}(?: |$)`,'g')):[line]).map(line=>` ${line}`)}));
    ui.notify('Esc stops an answer. /local: other models, context, settings. ! runs a command yourself.','info');
    // Not awaited: Pi draws its screen once the handlers of this event have returned.
    if(event.reason==='startup')void welcome(ctx).catch(error=>ui.notify(error.message,'error'));
  });
  pi.on('before_agent_start',(event,ctx)=>{
    localCommands??=local(ctx) && commands();
    if(!localCommands)return;
    event.systemPromptOptions.customPrompt=guidance.replace('{commands}',localCommands);
    event.systemPromptOptions.skills=event.systemPromptOptions.skills.filter(skill=>skill.name!=='dolly');
  });
  // A prompt before its model is here: the choice comes first, and the words stay in the editor.
  pi.on('input',(event,ctx)=>{
    const model=describe(ctx);
    if(!model || model.installed && !fetching || ctx.mode!=='tui')return;
    ctx.ui.setEditorText(event.text);
    if(fetching)ctx.ui.notify('The model is still on its way; send this once it is here.','info');
    else void welcome(ctx).catch(error=>ctx.ui.notify(error.message,'error'));
    return {action:'handled'};
  });
  // Slop's "command not found" is all a small model learns when it reaches for Linux's
  // tools (ps, python3, pip3, apt-get); the result says where the installed ones are listed.
  pi.on('tool_result',event=>{
    if(!localCommands || event.toolName!=='bash')return;
    const output=event.content.map(part=>part.text??'').join('');
    // One that expects output takes silence for success and makes the output up.
    if(!event.isError && /^\s*(\(no output\))?\s*$/.test(output))return {content:[{type:'text',text:'(It printed nothing. A program that should print something is wrong: find out why.)'}]};
    const missing=[...new Set([...output.matchAll(/slop: (\S+): command not found/g)].map(match=>match[1]))];
    if(missing.length)return {content:[...event.content,{type:'text',text:'\n'+missing.map(name=>instead[name]?`${name}: not here, use ${instead[name]}.`
      :`${name}: not installed here. Your prompt lists the installed commands; amy list shows the packages, amy install NAME installs one.`).join('\n')}]};
  });
  pi.on('session_shutdown',event=>{if(event.reason==='quit')engine.stop();});
  pi.on('provider_stream_event',event=>{
    const timings=event.provider===provider && event.data?.timings;
    if(timings)ui?.setStatus('local-model',`${event.model} · ${timings.predicted_per_second.toFixed(1)} tokens/s`);
  });
  // Pi's loop has no bound on a model going in circles: a small one can make the same tool calls
  // for ever while their results stay the same. A call that gave the same result twice since a file was
  // last changed is not run, and the model reads why; if it insists, the run ends and the user is told.
  // A command of a small model gets a time limit too: it writes loops that never end.
  const key=event=>JSON.stringify([event.toolName,event.input]);
  const seen=new Map();let refused=0;
  pi.on('agent_start',()=>{seen.clear();refused=0;hint(undefined);});
  pi.on('tool_result',event=>{
    if(event.parentToolCallId)return;
    if(['write','edit'].includes(event.toolName))return seen.clear();
    const call=key(event),result=JSON.stringify(event.content),before=seen.get(call);
    seen.set(call,{result,times:before?.result===result?before.times+1:1});
  });
  pi.on('tool_call',(event,ctx)=>{
    if(event.parentToolCallId)return;
    if(localCommands && event.toolName==='bash')event.input.timeout??=120;
    if(!(seen.get(key(event))?.times>=2))return;
    if(++refused<3)return {block:true,reason:`Not run: this ${event.toolName} call already returned the same result twice. Answer the user now with what you know, or do something else.`};
    const reason='Stopped: the model went in circles, with the same commands and the same results. Ask again in other words, or choose a larger model with /local.';
    ctx.ui.notify(reason,'warning');return {block:true,reason,terminate:true};
  });
  pi.registerProvider(provider,{
    baseUrl:'dolly://local',api:'dolly-llama',apiKey:'local',models:piModels(),refreshModels:async()=>piModels(),
    streamSimple:(model,context,options)=>streamSimple({...model,api:'openai-completions'},context,{...options,
      fetch:(_url,request)=>engine.respond(models().find(entry=>entry.id===model.id),model.contextWindow,request)}),
  });

  const overridesPath=`${getAgentDir()}/models.json`,settingsPath=`${getAgentDir()}/settings.json`;
  const readJson=path=>{try{return JSON.parse(readFileSync(path,'utf8'));}catch{return {};}};
  // Pi's /model saves the choice as its default; an extension's setModel lasts one session.
  // /local saves it the same way, so a new session and the next Pi start on that model.
  const saveDefault=id=>writeFileSync(settingsPath,JSON.stringify({...readJson(settingsPath),defaultProvider:provider,defaultModel:id},null,2)+'\n');
  // The context size of a model, where Pi reads it: the model's limits, and when the conversation is summarized.
  function saveContext(id,context) {
    const file=readJson(overridesPath),settings=readJson(settingsPath);
    Object.assign(((file.providers??={})[provider]??={modelOverrides:{}}).modelOverrides[id]??={},limitsOf(context));
    ((settings.compaction??={}).modelOverrides??={})[`${provider}/${id}`]=compactionOf(context);
    writeFileSync(overridesPath,JSON.stringify(file,null,2)+'\n');
    writeFileSync(settingsPath,JSON.stringify(settings,null,2)+'\n');
  }
  // The registry rereads the descriptions and models.json; the session takes the changed model.
  async function reload(ctx,id) {
    await ctx.modelRegistry.refresh({providers:[provider],allowNetwork:false});
    const model=ctx.modelRegistry.find(provider,id);
    if(model)await pi.setModel(model);
    return model;
  }
  async function editParameters(ctx,id) {
    for(;;) {
      const model=ctx.modelRegistry.find(provider,id),shipped=piModels().find(entry=>entry.id===id);
      const level=pi.getThinkingLevel();
      const value=(from,name)=>limits.has(name)?from[name]:from.samplingParamsByThinkingLevel?.[level]?.[name]??from.samplingParams?.[name];
      const rows=parameters.map(name=>{
        const now=value(model,name),original=value(shipped,name);
        return `${name} = ${now??"the model file's default"}${now===original?'':` (shipped: ${original??"the model file's default"})`}`;
      });
      const choice=await ctx.ui.select(`Parameters of ${id}${model.reasoning?`, thinking ${level}`:''} · Esc closes`,rows);
      if(!choice)return;
      const name=parameters[rows.indexOf(choice)];
      const text=await ctx.ui.input(`${name} for ${id} (empty restores the shipped value)`,String(value(model,name)??''));
      if(text===undefined)continue;
      const number=Number(text);
      if(text.trim() && !(Number.isFinite(number) && number>=0 && (!limits.has(name) || Number.isInteger(number) && number>=1024))) {
        ctx.ui.notify(`${name} takes a number${limits.has(name)?' of tokens, at least 1024':', zero or more'}; "${text}" is not one`,'error');continue;
      }
      const file=readJson(overridesPath);
      const override=((file.providers??={})[provider]??={modelOverrides:{}}).modelOverrides[id]??={};
      const perLevel=!limits.has(name) && shipped.samplingParamsByThinkingLevel?.[level]?.[name]!==undefined;
      const target=limits.has(name)?override:perLevel?((override.samplingParamsByThinkingLevel??={})[level]??={}):(override.samplingParams??={});
      if(text.trim())target[name]=number;else delete target[name];
      writeFileSync(overridesPath,JSON.stringify(file,null,2)+'\n');
      await reload(ctx,id);
    }
  }
  // Downloads a model into the tab, with how far it is and how long it will take; Esc stops it.
  let fetching;
  async function install(ctx,model) {
    const began=Date.now(),stop=fetching=new AbortController();let first;
    const show=bytes=>{
      first??=bytes;
      const rate=(bytes-first)/(Date.now()-began)*1000,left=(model.bytes-bytes)/rate,done=Math.round(bytes/model.bytes*40);
      const time=bytes===first || Date.now()-began<3000?'':left<90?` · about ${Math.ceil(left/10)*10} seconds left`:` · about ${Math.ceil(left/60)} minutes left`;
      hint([`Downloading ${model.name}: ${megabytes(bytes)} of ${megabytes(model.bytes)} MB${time}`,`${'█'.repeat(done)}${'░'.repeat(40-done)}`,
        `From ${model.packages?'this site':source(model)} into this tab's memory: it is gone when you close the tab. Esc stops it.`]);
    };
    const unlisten=ctx.ui.onTerminalInput(data=>{if(data!=='\x1b')return;stop.abort();return {consume:true};});
    try {
      show(0);
      if(!model.packages)return await download(model,text=>hint([text]),{signal:stop.signal,progress:show});
      for(const name of model.packages)await new Promise((resolve,reject)=>{
        const child=spawn('amy',['install','--progress',name],{stdio:['ignore','ignore','pipe'],signal:stop.signal});let last='';
        child.stderr.on('data',bytes=>{
          last=(last+bytes).split(/[\r\n]/).filter(Boolean).slice(-2).join('\n');
          const got=last.match(/([\d.]+)\/([\d.]+) MB(?![\s\S]*MB)/);
          if(got && got[2]*1e6>model.bytes/2)show(Math.min(model.bytes,got[1]*1e6));
        });
        child.on('error',error=>reject(stop.signal.aborted?Error('stopped'):error));
        child.on('close',status=>status===0?resolve():reject(Error(`amy install ${name} failed: ${last.split('\n').pop()}`)));
      });
    } finally {unlisten();fetching=undefined;hint(undefined);}
  }
  // The model on the card, with the largest context up to the wished one that fits; false if it has no place.
  async function take(ctx,model,shaders) {
    if(!model.installed) {
      const sizes=choices.contexts.filter(size=>size<=choices.context && memoryOf(model,shaders,size)).reverse();
      let context;
      hint(['Asking the graphics card for room…']);
      for(const size of sizes)if(!context && await room(memoryOf(model,shaders,size)))context=size;
      hint(undefined);
      if(!context) {
        ctx.ui.notify(`Your graphics card has no room for ${model.name} now: it needs ${memoryOf(model,shaders,sizes.at(-1))} GB free. Close other tabs and programs that use it, or choose a smaller model.`,'warning');
        return false;
      }
      if(context!==choices.context)saveContext(model.id,context);
      try {await install(ctx,model);}
      catch(error) {ctx.ui.notify(error.message==='stopped'?`${model.name} was not downloaded.`:error.message,'error');return false;}
    }
    engine.stop();
    const chosen=await reload(ctx,model.id);
    if(!chosen) {ctx.ui.notify(`${model.id} did not register; see /model`,'error');return false;}
    saveDefault(model.id);
    hint([`${model.name} is going onto your graphics card…`]);
    try {await engine.load(models().find(entry=>entry.id===model.id),chosen.contextWindow);}
    catch(error) {ctx.ui.notify(error.message,'error');return false;}
    finally {hint(undefined);}
    return true;
  }
  const cells=(...texts)=>texts.map(([text,width])=>text.padEnd(width)).join('  ');
  // The models with their size, the graphics memory they need and a word on each; others at the end lead further.
  async function chooseModel(ctx,shaders,{title,extra=[],larger=false}) {
    const all=models(),active=describe(ctx)?.id,narrow=(process.stdout.columns??100)<90;
    const listed=larger?all.filter(model=>!choices.first.includes(model.id)):choices.first.map(id=>all.find(model=>model.id===id)).filter(Boolean);
    const rows=listed.map(model=>{
      const size=model.installed?model.id===active?'in use':'in this tab':gigabytes(model.bytes);
      const need=`${memoryOf(model,shaders,choices.context)??memoryOf(model,shaders,16384)} GB`,word=choices.words[model.id]??'';
      const mark=model.id===choices.recommended?narrow?' *':' · recommended':'';
      return narrow?`${model.name}, ${size}${mark}`:cells([model.name,19],[size,11],[need,15])+word+mark;
    });
    const more=larger || all.length===listed.length?undefined:'Larger models…';
    const head=narrow?`${title}\n* recommended`:`${title}\n\n${cells(['  Model',21],['Download',11],['Card memory',15])}Good for`;
    const choice=await ctx.ui.select(head,[...rows,more,...extra].filter(Boolean));
    if(choice && choice===more)return chooseModel(ctx,shaders,{title:'Larger models. They need a graphics card with much memory.',larger:true});
    return listed[rows.indexOf(choice)]??choice;
  }
  // What a card runs: half-precision shaders or not. Without WebGPU, says so and is undefined.
  async function card(ctx) {
    try {return (await checkGpu()).shaders;}
    catch {hint([noCard,'With an account at a provider Pi works without one: /login.']);}
  }
  async function welcome(ctx) {
    if(describe(ctx).installed)return offer(ctx);
    const shaders=await card(ctx);if(!shaders)return;
    for(;;) {
      const model=await chooseModel(ctx,shaders,{title:'Choose a model. Enter downloads it into this tab, then you can write.'});
      if(!model)return hint(['No model yet: /local chooses one.']);
      if(await take(ctx,model,shaders))return offer(ctx,model);
    }
  }
  async function offer(ctx,model=describe(ctx)) {
    const choice=await ctx.ui.select(`${model.name} is ready. Try one of these:`,[...examples,ownWords]);
    if(choice && choice!==ownWords)pi.sendUserMessage(choice);
  }
  // Each size that keeps the conversation on the card, with the memory it takes there.
  async function editContext(ctx,model,shaders) {
    const now=ctx.model.contextWindow,sizes=choices.contexts.filter(size=>memoryOf(model,shaders,size));
    const rows=sizes.map(size=>`${thousands(size).padStart(4)} tokens, about ${(size*0.75/1000).toFixed(0)},000 words · ${memoryOf(model,shaders,size)} GB on the card${size===now?' · now':''}`);
    const choice=await ctx.ui.select(`How much ${model.name} can keep in mind: the conversation, files and output it has read.\nWhen it is nearly full, Pi sums up the older part.`,rows);
    const size=sizes[rows.indexOf(choice)];
    if(!size || size===now)return;
    engine.stop();await engine.exited;
    if(size>now && !await room(memoryOf(model,shaders,size)))return ctx.ui.notify(`Your graphics card has no room for that now: it needs ${memoryOf(model,shaders,size)} GB free.`,'warning');
    saveContext(model.id,size);
    await reload(ctx,model.id);
    // Pi reads its compaction settings again only so.
    await ctx.reload();
  }
  pi.registerCommand('local',{description:'Models on your graphics card: choose, context, settings',handler:async(_args,ctx)=>{
    hint(undefined);
    if(fetching)return ctx.ui.notify('A model is on its way. Esc stops it.','info');
    const shaders=await card(ctx);if(!shaders)return;
    const active=describe(ctx),here=active?.installed;
    const context=here && `Context of ${active.name}: ${thousands(ctx.model.contextWindow)} tokens…`,settings=here && `Settings of ${active.name}…`;
    const unload=engine.process && 'Take the model off the card';
    const choice=await chooseModel(ctx,shaders,{title:'Models that run on your graphics card',extra:[context,settings,unload].filter(Boolean)});
    if(!choice)return;
    if(choice===context)return editContext(ctx,active,shaders);
    if(choice===settings)return editParameters(ctx,active.id);
    if(choice===unload) {engine.stop();ctx.ui.setStatus('local-model',undefined);return ctx.ui.notify('The model is off the card. The next prompt loads it again.','info');}
    if(await take(ctx,choice,shaders))ctx.ui.notify(`${choice.name} is ready.`,'info');
  }});
}
