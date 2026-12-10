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
// A model with no package comes from its source, through the page's HTTP broker: written as it
// arrives and kept only if its SHA-256 is the description's. status(text) tells how far it is.
export async function download(model,status) {
  const {url,sha256}=model.source,host=new URL(url).host,part=`${model.path}.part`;
  let file,bytes=0;
  try {
    const response=await fetch(url);
    if(!response.ok)throw Error(`${host} answered ${response.status} for ${url}`);
    file=openSync(part,'w');
    const reader=response.body.getReader();
    for(let shown=0,chunk;!(chunk=await reader.read()).done;) {
      bytes+=writeSync(file,chunk.value);
      if(Date.now()-shown<500)continue;
      shown=Date.now();
      status(`Downloading ${model.id} from ${host}: ${megabytes(bytes)} of ${megabytes(model.bytes)} MB`);
    }
    closeSync(file);file=undefined;
    status(`Checking the SHA-256 of ${model.id}…`);
    const digest=await new Promise((resolve,reject)=>execFile('sha256sum',[part],(error,output)=>error?reject(error):resolve(output.split(' ')[0])));
    if(digest!==sha256)throw Error(`The file from ${host} is not ${model.name}: its SHA-256 is ${digest}, not ${sha256}. It was removed.`);
    renameSync(part,model.path);
  } catch(error) {
    if(file!==undefined)closeSync(file);
    try{unlinkSync(part);}catch{}
    if(error.code!=='EIO')throw error;
    throw Error(bytes?`The download from ${host} broke off after ${megabytes(bytes)} of ${megabytes(model.bytes)} MB; choose the model again to start over`
      :`${host} cannot be reached from this page: a proxy or firewall may block it`);
  }
}
