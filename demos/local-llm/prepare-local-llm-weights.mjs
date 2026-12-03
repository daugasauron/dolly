#!/usr/bin/env node
// usage: prepare-local-llm-weights.mjs OUTPUT IMAGE...
// Stages each model whose package is selected, from its description models/ID.json, as
// OUTPUT/ID/: the description, the license and the pinned upstream GGUF.
import {execFile} from 'node:child_process';
import {readdirSync,readFileSync} from 'node:fs';
import {copyFile,mkdir,rename,stat} from 'node:fs/promises';
import {resolve} from 'node:path';
import {promisify} from 'node:util';

const run=promisify(execFile);
const root=new URL('../../',import.meta.url).pathname,models=resolve(root,'demos/local-llm/models');
const [output,...images]=process.argv.slice(2);
for(const name of readdirSync(models)) {
  const id=name.slice(0,-5),model=JSON.parse(readFileSync(resolve(models,name),'utf8'));
  if(!model.packages.some(image=>images.includes(image)))continue;
  const cached=resolve(root,`.cache/${id}-${model.source.sha256}.gguf`);
  await run('bash',[resolve(root,'scripts/fetch-verified-file.sh'),model.source.url,model.source.sha256,cached]);
  const directory=resolve(output,id),[[file,size]]=Object.entries(model.files),staged=resolve(directory,file);
  if((await stat(cached)).size!==size)throw Error(`${id}: the weights are not the ${size} bytes its description names`);
  await mkdir(directory,{recursive:true});
  // Copying gigabytes is the slow part: weights staged at their size stay, and the build checks their hash.
  if((await stat(staged).catch(()=>null))?.size!==size) {
    await copyFile(cached,staged+'.tmp');await rename(staged+'.tmp',staged);
  }
  await copyFile(resolve(models,name),resolve(directory,name));
  await copyFile(resolve(root,'demos/local-llm',model.source.license),resolve(directory,'LICENSE'));
  console.log(`dolly: prepared ${id}, ${size} bytes`);
}
