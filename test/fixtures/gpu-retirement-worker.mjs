import "../../host/gpu/worker.mjs";

// Real GPU work finishes normally; the test controls when completion becomes
// visible to the provider, making retirement accounting deterministic.
let hold=true;
let phase="release";
// Compiles finish when the test says, too.
let holdCompiles=false;
const compiles=[];
const pending=[];
const requestDevice=GPUAdapter.prototype.requestDevice;
GPUAdapter.prototype.requestDevice=async function(...args) {
  const device=await requestDevice.apply(this,args);
  const completed=device.queue.onSubmittedWorkDone.bind(device.queue);
  const submit=device.queue.submit.bind(device.queue);
  // The provider's empty submissions (Firefox settles completions at one) are not work.
  device.queue.submit=(...commands)=>{submit(...commands);if(commands[0]?.length)postMessage({type:"test-submit"});};
  device.queue.onSubmittedWorkDone=()=>{
    postMessage({type:"test-fence",phase});
    return completed().then(()=>hold?new Promise(resolve=>{
      pending.push(resolve);postMessage({type:"test-held"});
    }):undefined);
  };
  const compile=device.createComputePipelineAsync.bind(device);
  device.createComputePipelineAsync=async descriptor=>{
    const pipeline=await compile(descriptor);
    if(holdCompiles)await new Promise(resolve=>{compiles.push(resolve);postMessage({type:"test-compile-held"});});
    return pipeline;
  };
  return device;
};
self.addEventListener("message",({data})=>{
  if(!data.type?.startsWith("test-"))return;
  postMessage({type:"test-heard"});
  if(data.type==="test-phase")phase=data.phase;
  if(data.type==="test-compiles"){
    holdCompiles=data.hold;
    for(const resolve of compiles.splice(0,holdCompiles?data.count??0:compiles.length))resolve();
  }
  if(data.type!=="test-completion")return;
  if(data.count){for(let n=0;n<data.count;n++)pending.shift()?.();return;}
  hold=data.hold;
  if(!hold)for(const resolve of pending.splice(0))resolve();
});
