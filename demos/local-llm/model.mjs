import {execFile} from 'node:child_process';
import {closeSync,openSync,readdirSync,readFileSync,renameSync,statSync,unlinkSync,writeSync} from 'node:fs';
// A model is its description, ID.json, beside the weight files it names; a model package
// installs both. The image also holds the descriptions of the models it does not bundle.
export const directory='/usr/share/dolly/llm';
export function models() {
  return readdirSync(directory).filter(name=>name.endsWith('.json')).map(name=>{
    const model={id:name.slice(0,-5),...JSON.parse(readFileSync(`${directory}/${name}`,'utf8'))};
    const sizes=Object.entries(model.files);
    model.bytes=sizes.reduce((total,[,bytes])=>total+bytes,0);
    model.path=`${directory}/${sizes[0][0]}`;
    model.installed=sizes.every(([file,bytes])=>{try{return statSync(`${directory}/${file}`).size===bytes;}catch{return false;}});
    return model;
  }).sort((a,b)=>a.bytes-b.bytes);
}

const megabytes=bytes=>(bytes/1e6).toFixed(0);
const sizeOf=path=>{try{return statSync(path).size;}catch{return 0;}};
const retries=3;
// A model with no package comes from its source, through the page's HTTP broker: written as it
// arrives and kept only if its SHA-256 is the description's. status(text) tells how far it is.
// A break keeps the file, and a range request continues it: retried here, then when the model
// is chosen again, or after signal stopped it. progress(bytes) says how much has come.
export async function download(model,status,{signal,progress=()=>{}}={}) {
  const {url,sha256}=model.source,host=new URL(url).host,part=`${model.path}.part`;
  for(let retry=1;;retry++) try {
    if(sizeOf(part)<model.bytes)await receive(model,part,{signal,progress});
    break;
  } catch(error) {
    if(signal?.aborted)throw Error('stopped');
    const bytes=error.code==='EIO'?sizeOf(part):0;
    if(!bytes)try{unlinkSync(part);}catch{}
    if(error.code!=='EIO')throw error;
    if(!bytes)throw Error(`${host} cannot be reached from this page: a proxy or firewall may block it`);
    const broke=`The download from ${host} broke off after ${megabytes(bytes)} of ${megabytes(model.bytes)} MB`;
    if(retry>retries)throw Error(`${broke}; choose the model again to continue`);
    status(`${broke}; trying again (${retry} of ${retries})…`);
    await new Promise(resolve=>setTimeout(resolve,retry*2000));
  }
  status(`Checking the SHA-256 of ${model.id}…`);
  const digest=await new Promise((resolve,reject)=>execFile('sha256sum',[part],(error,output)=>error?reject(error):resolve(output.split(' ')[0])));
  if(digest!==sha256) {
    unlinkSync(part);
    throw Error(`The file from ${host} is not ${model.name}: its SHA-256 is ${digest}, not ${sha256}. It was removed.`);
  }
  renameSync(part,model.path);
}

// Appends to the file from its end: only a 206 for exactly the rest is appended, a 200 starts over.
async function receive(model,part,{signal,progress}) {
  const {url}=model.source,host=new URL(url).host,offset=sizeOf(part);
  const response=await fetch(url,{signal,...offset && {headers:{range:`bytes=${offset}-`}}});
  const range=response.headers.get('content-range');
  const append=response.status===206 && range===`bytes ${offset}-${model.bytes-1}/${model.bytes}`;
  if(!append && response.status!==200)throw Error(`${host} answered ${response.status}${range?` (${range})`:''} for ${url}${offset?` from byte ${offset}`:''}`);
  const file=openSync(part,append?'a':'w');
  try {
    const reader=response.body.getReader();
    for(let bytes=append?offset:0,shown=0,chunk;!(chunk=await reader.read()).done;) {
      bytes+=writeSync(file,chunk.value);
      if(Date.now()-shown<500)continue;
      shown=Date.now();
      progress(bytes);
    }
  } finally {closeSync(file);}
}
