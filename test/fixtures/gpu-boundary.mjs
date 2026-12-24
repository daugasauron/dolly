import {DOLLY_GPU_SLOTS as slots} from "../../host/gpu/abi.mjs";

const check=(value,message)=>{if(!value)throw Error(message);};

// The provider heard the test's order before the next request, which does not wait in its message queue.
const tell=(worker,order)=>new Promise(resolve=>{
  worker.addEventListener("message",function listener({data}){if(data.type==="test-heard"){worker.removeEventListener("message",listener);resolve();}});
  worker.postMessage(order);
});

async function gpuFixture(workerUrl=new URL("../../host/gpu/worker.mjs",import.meta.url), surface=true, placeholder=false) {
  // The mailbox's slots, each of 64 bytes and a 256 KiB reply; packets go after them.
  const megabyte=1024*1024, pages=16*(2+Math.ceil(slots*(64+256*1024)/megabyte));
  const heap=new WebAssembly.Memory({initial:BigInt(pages),maximum:BigInt(pages+32),shared:true,address:"i64"});
  let memory=heap.buffer, address=(pages/16-1)*megabyte;
  const control=new Int32Array(new SharedArrayBuffer(32)),request=new BigInt64Array(control.buffer);
  const mailbox=64;
  const worker=new Worker(workerUrl,{type:"module"});
  // The runtime Worker's end of the port, which configures the provider and hears its status (bridge.mjs).
  const {port1:port,port2}=new MessageChannel();
  // A canvas the page shows, as the display's (gpu.mjs): its frames are presented, so the
  // texture it lends expires at its next animation frame.
  const canvas=placeholder?document.body.appendChild(document.createElement("canvas")).transferControlToOffscreen()
    :surface?new OffscreenCanvas(64,64):undefined;
  // As the page (gpu.mjs): once the Worker has loaded, the canvas and the other end of the port.
  await new Promise(resolve=>worker.addEventListener("message",resolve,{once:true}));
  worker.postMessage({port:port2,canvas},canvas?[port2,canvas]:[port2]);
  port.postMessage({type:"configure",memory:heap,mailbox,control:control.buffer});
  let sequence=0,scope=1;
  function packet(op,body=[]) {
    const bytes=new Uint8Array(32+body.length),v=new DataView(bytes.buffer);
    v.setUint32(4,op,true);v.setBigUint64(8,BigInt(scope),true);v.setBigUint64(16,BigInt(++sequence),true);
    v.setUint32(24,body.length,true);bytes.set(body,32);return bytes;
  }
  function record(op,size,id) {
    const bytes=new Uint8Array(size),v=new DataView(bytes.buffer);
    v.setUint32(0,op,true);v.setUint32(4,size,true);
    if(size>=16)v.setBigUint64(8,BigInt(id),true);
    return {bytes,v};
  }
  function batch(records) {
    const body=new Uint8Array(8+records.reduce((n,r)=>n+r.bytes.length,0));
    new DataView(body.buffer).setUint32(0,records.length,true);let at=8;
    for(const r of records){body.set(r.bytes,at);at+=r.bytes.length;}return packet(2,body);
  }
  // One request is admitted at a time, as the runtime Worker's dispatch waits for each (bridge.mjs).
  let admitted=Promise.resolve();
  function admit(ask) {
    const status=admitted.then(async()=>{
      ask();Atomics.store(control,0,1);Atomics.notify(control,0);
      await Atomics.waitAsync(control,0,1,5000).value;
      check(Atomics.load(control,0)===0,"GPU admission timed out");
      return -Atomics.load(control,1);
    });
    admitted=status.catch(()=>{});
    return status;
  }
  async function send(bytes, mutate) {
    // Each program's reply is in its scope's slot, as the kernel numbers them (slot = (scope - 1) % slots).
    const slot=(new DataView(bytes.buffer).getUint32(8,true)-1)%slots, reply=new Int32Array(memory,mailbox+slot*(64+256*1024),16);
    const refused=await admit(()=>{
      new Uint8Array(memory,address,bytes.length).set(bytes);Atomics.store(reply,0,0);
      request[1]=BigInt(address);request[2]=BigInt(bytes.length);
    });
    if(refused)return refused;
    mutate?.();
    const end=performance.now()+10000;
    while(!Atomics.load(reply,0) && performance.now()<end)await new Promise(r=>setTimeout(r,1));
    check(Atomics.load(reply,0)===1,"GPU completion timed out");return Atomics.load(reply,3);
  }
  // A program's end, as the kernel tells it: address 0 and the scope.
  const cancel=scope=>admit(()=>{request[1]=0n;request[2]=BigInt(scope);});
  return {worker,port,get memory(){return memory;},mailbox,get address(){return address;},packet,record,batch,send,
    cancel,
    setScope:id=>{scope=id;}, grow(){heap.grow(32n);memory=heap.buffer;address=pages/16*megabyte;}};
}

export async function gpuBoundaryProof({surface=true}={}) {
  const {DOLLY_ERRNO:E}=await import("../../page/process-constants.mjs");
  const fixture=await gpuFixture(undefined,surface);
  const {worker,mailbox,packet,record,batch,send,setScope}=fixture;
  let {memory,address}=fixture;
  try {
    check(await send(packet(1,new Uint8Array(16)))===0,"GPU open failed");
    fixture.grow();({memory,address}=fixture);
    check(await send(packet(6))===0,"GPU info failed");
    const limits=new DataView(memory,mailbox+64,80);
    const maxBuffer=limits.getBigUint64(8,true);
    check(limits.getUint32(0,true)<=1 && limits.getUint32(4,true)===16 && maxBuffer>0n,"GPU limits differ from the admitted contract");
    check(await send(packet(7))===0,"GPU capabilities failed");
    const capabilities=new DataView(memory,mailbox+64,128);
    check(capabilities.getUint32(0,true)&128,"Large batch capability missing");
    check(capabilities.getBigUint64(8,true)===maxBuffer && capabilities.getUint32(4,true)===0xffffffff && capabilities.getBigUint64(16,true)===0x1fffffffffffffn,"GPU capability counts differ");
    check(new Uint8Array(memory,mailbox+64+96,32).every(n=>n===0),"Nonzero reserved capabilities");
    check(await send(packet(99))===E.ENOTSUP,"Unknown GPU operation accepted");
    // All records must have valid byte spans before earlier records can allocate.
    const first=record(1,32,1);first.v.setBigUint64(16,16n,true);first.v.setUint32(24,8,true);
    const malformed=record(2,32,1);malformed.v.setUint32(24,32,true);malformed.v.setUint32(28,0xffffffff,true);
    check(await send(batch([first,malformed]))===E.EINVAL,"Malformed upload accepted");
    check(await send(batch([...Array(1023).fill(first),malformed]))===E.EINVAL,"Late malformed record in large batch accepted");
    check(await send(batch(Array(1025).fill(first)))===E.E2BIG,"GPU command quota bypassed");
    const vertex=record(14,72,2);vertex.v.setUint32(32,1,true);vertex.v.setUint32(36,1,true);
    vertex.v.setUint32(40,16,true);vertex.v.setUint32(44,1,true);vertex.v.setUint32(52,4,true);vertex.v.setUint32(56,4,true);
    vertex.bytes[64]=118;vertex.bytes[65]=102;
    check(await send(batch([first,vertex]))===E.EINVAL,"Vertex attribute beyond stride accepted");
    const group=record(6,32+17*24,2);group.v.setUint32(24,17,true);
    check(await send(batch([first,group]))===E.EINVAL,"Binding count limit bypassed");
    check(await send(batch([first]))===0,"Rejected batch had allocation side effects");
    // Mutable Wasm bytes must not change an admitted command's handle.
    const release=record(12,16,1);
    check(await send(batch([release]),()=>new Uint8Array(memory,address,1024).fill(255))===0,"Provider retained guest packet bytes");
    check(await send(batch([release]))===E.EBADF,"Stale resource handle accepted");
    const huge=record(1,32,2);huge.v.setBigUint64(16,maxBuffer+1n,true);huge.v.setUint32(24,8,true);
    check(await send(batch([huge]))===E.ENOMEM,"GPU buffer quota bypassed");
    huge.v.setBigUint64(16,0x1fffffffffffffn,true);
    check(await send(batch([huge]))===E.ENOMEM,"Largest exact GPU integer was misdecoded");
    for(const size of [0x20000000000000n,0xffffffffffffffffn]) {
      huge.v.setBigUint64(16,size,true);
      check(await send(batch([huge]))===E.EINVAL,"Inexact GPU integer reached allocation");
    }
    huge.v.setBigUint64(16,16n,true);
    check(await send(batch([huge]))===0,"Allocation refusal poisoned the scope");
    const wideWrite=record(2,40,2);wideWrite.v.setUint32(28,4,true);
    for(const offset of [0x100000000n,0x1fffffffffffffn,0x20000000000000n,0xffffffffffffffffn]) {
      wideWrite.v.setBigUint64(16,offset,true);
      check(await send(batch([wideWrite]))===E.EINVAL,"Wide GPU offset escaped its buffer range");
    }
    const storage=record(1,32,3);storage.v.setBigUint64(16,16n,true);storage.v.setUint32(24,140,true);
    const readback=record(1,32,4);readback.v.setBigUint64(16,16n,true);readback.v.setUint32(24,9,true);
    const code=new TextEncoder().encode('@group(0) @binding(0) var<storage,read_write> out:array<f32>; override scale:f32; @compute @workgroup_size(1) fn main(@builtin(global_invocation_id)i:vec3u){out[i.x]=f32(i.x)*scale+1.0;}');
    const shader=record(3,(24+code.length+7)&~7,5);shader.v.setUint32(16,code.length,true);shader.bytes.set(code,24);
    const pipeline=record(16,64,6);pipeline.v.setBigUint64(16,5n,true);pipeline.v.setUint32(24,4,true);pipeline.v.setUint32(28,1,true);
    pipeline.bytes.set(new TextEncoder().encode('main'),32);pipeline.v.setUint32(40,5,true);pipeline.v.setFloat64(48,NaN,true);pipeline.bytes.set(new TextEncoder().encode('scale'),56);
    check(await send(batch([storage,readback,shader,pipeline]))===E.EINVAL,"Nonfinite shader constant accepted");
    pipeline.v.setFloat64(48,3,true);
    const bindings=record(6,56,7);bindings.v.setBigUint64(16,6n,true);bindings.v.setUint32(24,1,true);bindings.v.setBigUint64(32,3n,true);bindings.v.setBigUint64(48,16n,true);
    const compute=record(8,40,6);compute.v.setBigUint64(16,7n,true);[4,1,1].forEach((n,i)=>compute.v.setUint32(24+i*4,n,true));
    const copy=record(9,48,3);copy.v.setBigUint64(16,4n,true);copy.v.setBigUint64(40,16n,true);
    const submit={bytes:new Uint8Array(8)};new DataView(submit.bytes.buffer).setUint32(0,13,true);new DataView(submit.bytes.buffer).setUint32(4,8,true);
    const map=record(10,32,4);map.v.setBigUint64(24,16n,true);
    check(await send(batch([storage,readback,shader,pipeline,bindings,compute,copy,submit,map]))===0,"Compute with override constants failed");
    const body=new Uint8Array(24),readView=new DataView(body.buffer);readView.setBigUint64(0,4n,true);readView.setBigUint64(16,16n,true);
    check(await send(packet(4,body))===0,"Compute readback failed");
    check([...new Float32Array(memory,mailbox+64,4)].join(',')==='1,4,7,10',"Wrong compute override result");
    const capture=record(17,32,4);capture.v.setUint32(24,2,true);capture.v.setUint32(28,2,true);
    check(await send(batch([capture]))===E.EINVAL,"Compute-only scope captured a surface");
    // A process's exit closes its scope at once, not at Firefox's 100 ms completion timer (bug 1870699).
    const closing=performance.now();
    check(await send(packet(5))===0,"GPU close failed");
    check(performance.now()-closing<50,`GPU close took ${Math.round(performance.now()-closing)} ms`);
    check(await send(packet(3))===E.ESTALE,"Closed GPU scope accepted");
    if (surface) {
    setScope(1+slots);
    const surface=new Uint8Array(16);new DataView(surface.buffer).setUint32(0,64,true);new DataView(surface.buffer).setUint32(4,64,true);
    check(await send(packet(1,surface))===0,"Surface scope open failed");
    check(await send(packet(7))===0,"Capture capabilities failed");
    const features=new DataView(memory,mailbox+64,128).getUint32(0,true);
    check(features&16,"Capture capability missing");
    const frame=record(1,32,1);frame.v.setBigUint64(16,512n,true);frame.v.setUint32(24,9,true);
    const renderCode=new TextEncoder().encode('@vertex fn v(@builtin(vertex_index)i:u32)->@builtin(position)vec4f {let p=array<vec2f,3>(vec2f(-1,-1),vec2f(3,-1),vec2f(-1,3));return vec4f(p[i],0,1);} @fragment fn f()->@location(0)vec4f{return vec4f(1,.25,0,1);}');
    const rs=record(3,(24+renderCode.length+7)&~7,2);rs.v.setUint32(16,renderCode.length,true);rs.bytes.set(renderCode,24);
    const rp=record(4,48,3);rp.v.setBigUint64(16,2n,true);rp.v.setUint32(32,1,true);rp.v.setUint32(36,1,true);rp.bytes.set([118,102],40);
    check(await send(batch([frame,rs,rp]))===0,"Capture resources failed");
    capture.v.setBigUint64(8,1n,true);
    check(await send(batch([capture]))===E.EINVAL,"Capture without render accepted");
    const draw=record(7,64,3);[3,1,64,64].forEach((n,i)=>draw.v.setUint32(24+i*4,n,true));draw.v.setUint32(56,1,true);
    capture.v.setUint32(16,63,true);
    check(await send(batch([draw,capture,submit]))===E.EINVAL,"Out-of-bounds capture accepted");
    capture.v.setUint32(16,5,true);capture.v.setUint32(20,7,true);
    capture.v.setUint32(28,4,true);
    check(await send(batch([draw,capture,submit]))===E.EINVAL,"Undersized capture buffer accepted");
    capture.v.setUint32(28,2,true);
    capture.v.setBigUint64(8,4n,true);
    check(await send(batch([draw,capture,submit]))===E.EBADF,"Foreign capture buffer accepted");
    capture.v.setBigUint64(8,1n,true);
    const fm=record(10,32,1);fm.v.setBigUint64(24,512n,true);
    // Exercise the full command and timestamp capacity, then verify the pixels.
    check(await send(batch([...Array(1021).fill(draw),capture,submit,fm]))===0,"Maximum render batch failed");
    readView.setBigUint64(0,1n,true);readView.setBigUint64(16,512n,true);
    check(await send(packet(4,body))===0,"Captured pixels readback failed");
    const pixels=new Uint8Array(memory,mailbox+64,512),expected=features&32?[0,64,255,255]:[255,64,0,255];
    for(const at of [0,4,256,260])check(expected.every((n,i)=>Math.abs(pixels[at+i]-n)<=1),"Wrong captured colors or row stride");
    check(await send(packet(5))===0,"Capture scope close failed");
    } else {
      const size=new Uint8Array(16);new DataView(size.buffer).setUint32(0,64,true);new DataView(size.buffer).setUint32(4,64,true);
      setScope(1+slots);check(await send(packet(1,size))===E.ENOSYS,"Headless GPU accepted a display surface");
    }
    setScope(1+2*slots);check(await send(packet(1,new Uint8Array(16)))===0,"Validation scope open failed");
    const invalidUsage=record(1,32,1);invalidUsage.v.setBigUint64(16,16n,true);invalidUsage.v.setUint32(24,129,true);
    // MAP_READ | STORAGE passes packet checks but WebGPU rejects the combination, after the
    // batch is answered: the next WAIT reports it, once.
    for(const id of [1,2]){invalidUsage.v.setBigUint64(8,BigInt(id),true);check(await send(batch([invalidUsage]))===0,"Batch waited for WebGPU's validation");
      check(await send(packet(3))===E.EINVAL,"WebGPU validation error was not reported");}
    invalidUsage.v.setBigUint64(8,3n,true);invalidUsage.v.setUint32(24,8,true);
    check(await send(batch([invalidUsage]))===0&&await send(packet(3))===0,"Validation failure leaked into the next batch");
    check(await send(packet(5))===0,"Validation scope close failed");
    return {largeBatch:true,commandQuota:true,integerRanges:true,memoryGrowth:true,surfaceCapture:surface,captureBounds:surface,captureOwnership:surface,headlessCompute:!surface,malformedPacket:true,vertexLayout:true,bindingLimit:true,info:true,copiedPacket:true,staleHandle:true,allocationQuota:true,capabilities:true,computeConstants:true,closedScope:true,deviceValidation:true};
  } finally {worker.terminate();}
}

export async function gpuRetirementProof() {
  const {DOLLY_ERRNO:E}=await import("../../page/process-constants.mjs");
  const {worker,memory,mailbox,packet,record,batch,send,setScope}=await gpuFixture(
    new URL("./gpu-retirement-worker.mjs",import.meta.url));
  const create=id=>{
    const r=record(1,32,id);r.v.setBigUint64(16,16n,true);r.v.setUint32(24,8,true);return r;
  };
  const upload=id=>{
    const r=record(2,40,id);r.v.setUint32(24,32,true);r.v.setUint32(28,4,true);return r;
  };
  const allocated=async()=>{
    check(await send(packet(6))===0,"Retirement info failed");
    return new DataView(memory,mailbox+64,80).getBigUint64(72,true);
  };
  try {
    check(await send(packet(1,new Uint8Array(16)))===0,"Retirement scope open failed");
    const limit=4096;
    for(let base=0;base<limit;base+=1024)
      check(await send(batch(Array.from({length:Math.min(1024,limit-base)},(_,i)=>create(base+i+1))))===0,"Object setup failed");
    check(await send(batch([upload(1)]))===0,"Retirement upload failed");
    for(let base=0;base<limit;base+=1024)
      check(await send(batch(Array.from({length:Math.min(1024,limit-base)},(_,i)=>record(12,16,base+i+1))))===0,"Release waited for held queue completion");
    check(await send(batch([upload(1)]))===E.EBADF,"Released buffer handle remained usable");
    check(await allocated()===BigInt(limit*16),"Released allocations stopped counting before completion");
    await tell(worker,{type:"test-completion",hold:false});
    const end=performance.now()+10000;
    while(await allocated()!==0n) {
      check(performance.now()<end,"Completed allocations were never reclaimed");
      await new Promise(resolve=>setTimeout(resolve,10));
    }
    check(await send(batch([create(limit+1)]))===0,"An object after the retired ones was refused");
    await tell(worker,{type:"test-completion",hold:true});
    check(await send(batch([upload(limit+1),record(12,16,limit+1)]))===0,"Second retirement failed");
    await tell(worker,{type:"test-phase",phase:"close"});
    const fenced=new Promise(resolve=>worker.addEventListener("message",function listener({data}) {
      if(data.type!=="test-fence"||data.phase!=="close")return;
      worker.removeEventListener("message",listener);resolve();
    }));
    let closed=false;
    const closing=send(packet(5)).then(status=>{closed=true;return status;});
    await fenced;
    check(!closed,"Close released the scope before outstanding work settled");
    await tell(worker,{type:"test-completion",hold:false});
    check(await closing===0,"Retirement close failed");
    setScope(1+slots);
    check(await send(packet(1,new Uint8Array(16)))===0,"Retirement scope restart failed");
    check(await allocated()===0n,"Close and fence completion charged allocations twice");
    check(await send(packet(5))===0,"Restarted scope close failed");
    return {nonblockingRelease:true,staleHandles:true,retiredBytesCharged:true,retiredObjectsCharged:true,closeAndRestart:true};
  } finally {worker.terminate();}
}

// A lost device (destroyed here): said once; every request of a scope on it but CLOSE fails ENODEV
// with no notice of its own; CLOSE frees the scope, and one opened again works on a new device.
export async function gpuDeviceLostProof() {
  const {DOLLY_ERRNO:E}=await import("../../page/process-constants.mjs");
  const {worker,port,memory,mailbox,packet,record,batch,send,setScope}=await gpuFixture(
    new URL("./gpu-lost-worker.mjs",import.meta.url),false);
  const notices=[];
  port.onmessage=({data})=>{if(data.type==="status"&&data.error)notices.push(data.error);};
  const buffer=(id,usage)=>{const r=record(1,32,id);r.v.setBigUint64(16,16n,true);r.v.setUint32(24,usage,true);return r;};
  const read=new Uint8Array(24);new DataView(read.buffer).setBigUint64(0,2n,true);new DataView(read.buffer).setBigUint64(16,16n,true);
  try {
    check(await send(packet(1,new Uint8Array(16)))===0,"Scope open before the loss failed");
    check(await send(batch([buffer(1,12)]))===0,"A buffer before the loss failed");
    worker.postMessage({type:"test-lose"});
    for(const end=performance.now()+10000;!notices.length;await new Promise(resolve=>setTimeout(resolve,10)))
      check(performance.now()<end,"The loss was never said");
    for(const request of [packet(6),batch([buffer(2,9)]),packet(3),packet(4,read)])
      check(await send(request)===E.ENODEV,"A request of a scope on the lost device did not fail ENODEV");
    check(await send(packet(5))===0,"CLOSE of a scope on the lost device failed");
    // The slot's next scope, as the kernel numbers them (slot = (scope - 1) % slots).
    setScope(1+slots);
    check(await send(packet(1,new Uint8Array(16)))===0,"OPEN after the loss failed");
    const write=record(2,48,1);write.v.setUint32(24,32,true);write.v.setUint32(28,16,true);
    new Uint32Array(write.bytes.buffer,32,4).set([1,2,3,4]);
    const copy=record(9,48,1);copy.v.setBigUint64(16,2n,true);copy.v.setBigUint64(40,16n,true);
    const map=record(10,32,2);map.v.setBigUint64(24,16n,true);
    check(await send(batch([buffer(1,12),buffer(2,9),write,copy,record(13,8),map]))===0,"A copy on the new device failed");
    check(await send(packet(4,read))===0,"A readback on the new device failed");
    check([...new Uint32Array(memory,mailbox+64,4)].join(",")==="1,2,3,4","The new device copied wrong bytes");
    check(await send(packet(5))===0,"Close on the new device failed");
    check(notices.length===1&&notices[0].startsWith("GPU device lost"),`Not one notice of the loss: ${notices.join("; ")}`);
    return {lostOnce:true,lostRequests:"ENODEV",closedAndReopened:true};
  } finally {worker.terminate();}
}

// A scope queues 64 submissions; the next waits for the oldest. A surface's
// submissions that present nothing count only toward those 64, not its 3 frames.
export async function gpuSubmissionProof() {
  for (const size of [0, 64]) await queuedSubmissionsProof(size);
  return {boundedSubmissions:true,oldestCompletionUnblocks:true,surfaceSubmissions:true};
}
async function queuedSubmissionsProof(size) {
  const {worker,packet,record,batch,send}=await gpuFixture(
    new URL("./gpu-retirement-worker.mjs",import.meta.url));
  let submitted=0,held=0,finished=false;
  worker.addEventListener("message",({data})=>{
    if(data.type==="test-submit")submitted++;
    if(data.type==="test-held")held++;
  });
  try {
    check(await send(packet(1,new Uint8Array(new Uint32Array([size,size,0,0]).buffer)))===0,"Submission scope open failed");
    const buffers=[1,2].map(id=>{
      const r=record(1,32,id);r.v.setBigUint64(16,16n,true);r.v.setUint32(24,12,true);return r;
    });
    check(await send(batch(buffers))===0,"Submission buffers failed");
    const copy=record(9,48,1);copy.v.setBigUint64(16,2n,true);copy.v.setBigUint64(40,16n,true);
    const submit=record(13,8),bound=64;
    const completion=send(batch(Array.from({length:bound+1},()=>[copy,submit]).flat()))
      .then(status=>{finished=true;return status;});
    const deadline=performance.now()+10000;
    while(held<bound) {
      check(performance.now()<deadline,"GPU submissions never reached the limit");
      await new Promise(resolve=>setTimeout(resolve,1));
    }
    check(submitted===bound&&!finished,"More submissions ran than the scope may queue");
    await tell(worker,{type:"test-completion",count:1});
    check(await completion===0,"The oldest completion did not admit the next submission");
    while(held<bound+1) {
      check(performance.now()<deadline,"The last completion was never held");
      await new Promise(resolve=>setTimeout(resolve,1));
    }
    check(submitted===bound+1,"The last submission did not reach the GPU");
    await tell(worker,{type:"test-completion",hold:false});
    check(await send(packet(5))===0,"Submission scope close failed");
  } finally {worker.terminate();}
}

// A surface frame begun in one packet and submitted in a later one (BATCH_CONTINUE, as a frame
// of more records than a packet holds), and one whose SUBMIT waits for the queue's oldest frame:
// each spans the canvas's animation frames, and none may submit a texture that expired then.
export async function gpuSurfaceFrameProof() {
  const {DOLLY_ERRNO:E}=await import("../../page/process-constants.mjs");
  const {worker,port,packet,record,batch,send}=await gpuFixture(new URL("./gpu-retirement-worker.mjs",import.meta.url),true,true);
  const errors=[];
  port.onmessage=({data})=>{if(data.type==="status"&&data.error)errors.push(data.error);};
  const sleep=ms=>new Promise(resolve=>setTimeout(resolve,ms));
  const [width,height]=[320,240];
  const pass=record(40,104,0);
  pass.v.setUint32(16,1,true);pass.v.setUint32(20,width,true);pass.v.setUint32(24,height,true);
  pass.v.setUint32(80,1,true);[0,0.5,1,1].forEach((n,i)=>pass.v.setFloat32(88+i*4,n,true));
  const end=record(24,8),submit=record(13,8),frame=[pass,end,submit];
  const continued=records=>{const bytes=batch(records);new DataView(bytes.buffer).setUint32(36,1,true);return bytes;};
  try {
    await tell(worker,{type:"test-completion",hold:false});
    check(await send(packet(1,new Uint8Array(new Uint32Array([width,height,0,0]).buffer)))===0,"Surface frame scope open failed");
    for(let run=0;run<3;run++) {
      check(await send(continued([pass,end]))===0,"Continued surface pass failed");
      await sleep(100);
      check(await send(batch([submit]))===0,"Continued surface submit failed");
      check(await send(packet(3))===0,`A frame continued across packets submitted an expired texture: ${errors.join("; ")}`);
    }
    // Two frames queued and held; the next batch's first frame fills the queue, so its second
    // waits at SUBMIT with its texture taken until the queue's oldest frame completes.
    await tell(worker,{type:"test-completion",hold:true});
    check(await send(batch([...frame,...frame]))===0,"Held surface frames failed");
    const waiting=send(batch([...frame,...frame]));
    await sleep(100);
    await tell(worker,{type:"test-completion",hold:false});
    check(await waiting===0,"A frame waiting at SUBMIT failed");
    check(await send(packet(3))===0,`A frame that waited at SUBMIT submitted an expired texture: ${errors.join("; ")}`);
    // An upright phone's frame is higher than display@0's largest, and has fewer pixels.
    const sized=(width,height)=>{pass.v.setUint32(20,width,true);pass.v.setUint32(24,height,true);return batch(frame);};
    check(await send(sized(1170,2532))===0&&await send(packet(3))===0,`An upright phone's frame failed: ${errors.join("; ")}`);
    check(await send(sized(4096,2305))===E.EINVAL,"A frame of more pixels than the largest was drawn");
    check(await send(sized(1<<20,1))===E.EINVAL,"A frame wider than a texture was drawn");
    check(await send(packet(5))===0,"Surface frame scope close failed");
    return {continuedFrame:true,waitingFrame:true,uprightFrame:true};
  } finally {worker.terminate();}
}

// Programs beside each other: what one waits for (a compile, its frames, the queue) holds none of the
// others, each hears its own errors alone, and what bounds or orders them together still does.
export async function gpuProgramsBesideProof() {
  const {DOLLY_ERRNO:E}=await import("../../page/process-constants.mjs");
  const {worker,packet,record,batch,send,setScope,cancel}=await gpuFixture(new URL("./gpu-retirement-worker.mjs",import.meta.url));
  const as=(scope,make)=>{setScope(scope);return send(make());};
  const surface=size=>packet(1,new Uint8Array(new Uint32Array([size,size,0,0]).buffer));
  const buffer=(id,usage,size=16)=>{const r=record(1,32,id);r.v.setBigUint64(16,BigInt(size),true);r.v.setUint32(24,usage,true);return r;};
  const shader=id=>{
    const code=new TextEncoder().encode("@compute @workgroup_size(1) fn main() {}"),r=record(3,(24+code.length+7)&~7,id);
    r.v.setUint32(16,code.length,true);r.bytes.set(code,24);return r;
  };
  const pipeline=(id,of)=>{const r=record(5,40,id);r.v.setBigUint64(16,BigInt(of),true);r.v.setUint32(24,4,true);r.bytes.set(new TextEncoder().encode("main"),32);return r;};
  const forbidden=id=>buffer(id,129);
  // A request, and whether it was answered.
  const asked=(scope,make)=>{const r={answered:false};r.status=as(scope,make).then(status=>{r.answered=true;return status;});return r;};
  const heard=type=>new Promise(resolve=>worker.addEventListener("message",function listener({data}){
    if(data.type!==type)return;worker.removeEventListener("message",listener);resolve();}));
  const sleep=ms=>new Promise(resolve=>setTimeout(resolve,ms));
  try {
    await tell(worker,{type:"test-completion",hold:false});
    for(const scope of [1,2]) check(await as(scope,()=>packet(1,new Uint8Array(16)))===0,"Scope open failed");
    // A compile held in the first program: the second works, and neither hears the other's error.
    await tell(worker,{type:"test-compiles",hold:true});
    let held=heard("test-compile-held");
    const compiling=asked(1,()=>batch([shader(1),pipeline(2,1)]));
    await held;
    check(await as(2,()=>batch([forbidden(1)]))===0&&await as(2,()=>packet(3))===E.EINVAL,"A program did not hear its own error beside a compile");
    check(await as(2,()=>batch([buffer(2,8)]))===0&&await as(2,()=>packet(3))===0,"A program's work waited for another's compile");
    check(!compiling.answered,"The held compile was answered");
    await tell(worker,{type:"test-compiles",hold:false});
    check(await compiling.status===0&&await as(1,()=>packet(3))===0,"A program heard another's error");
    // Two compile at once, and the one that began first ends first: its error stays its own.
    await tell(worker,{type:"test-compiles",hold:true});
    held=heard("test-compile-held");
    const failing=asked(1,()=>batch([forbidden(3),shader(4),pipeline(5,4)]));
    await held;
    held=heard("test-compile-held");
    const beside=asked(2,()=>batch([shader(3),pipeline(4,3)]));
    await held;
    await tell(worker,{type:"test-compiles",hold:true,count:1});
    check(await failing.status===0&&await as(1,()=>packet(3))===E.EINVAL,"An error before a compile was lost");
    check(!beside.answered,"The second held compile was answered");
    await tell(worker,{type:"test-compiles",hold:false});
    check(await beside.status===0&&await as(2,()=>packet(3))===0,"A program heard the error of one that compiled beside it");
    // A program that ends while it compiles: its slot and its memory are free before the next opens.
    await tell(worker,{type:"test-compiles",hold:true});
    held=heard("test-compile-held");
    void as(1,()=>batch([shader(6),pipeline(7,6)])).catch(()=>{});
    await held;
    check(await cancel(1)===0,"The compiling program's end was refused");
    const next=asked(3,()=>packet(1,new Uint8Array(16)));
    check(await as(2,()=>batch([buffer(5,8)]))===0,"A program waited for one that ends");
    await sleep(50);
    check(!next.answered,"A program opened beside one whose memory was not yet given back");
    await tell(worker,{type:"test-compiles",hold:false});
    check(await next.status===0,"The next program did not open");
    check(await as(1+slots,()=>packet(1,new Uint8Array(16)))===0,"The ended program's slot stayed busy");
    // Three frames queued: what computes goes on, in the same program and in another; a fourth frame waits.
    check(await as(4,()=>surface(64))===0,"Surface open failed");
    const pass=record(40,104,0);
    pass.v.setUint32(16,1,true);pass.v.setUint32(20,64,true);pass.v.setUint32(24,64,true);pass.v.setUint32(80,1,true);
    const frame=[pass,record(24,8),record(13,8)];
    await tell(worker,{type:"test-completion",hold:true});
    for(let i=0;i<3;i++) check(await as(4,()=>batch(frame))===0,"A frame failed");
    const fourth=asked(4,()=>batch(frame));
    check(await as(2,()=>batch([buffer(6,8)]))===0,"A program waited for another's frames");
    await sleep(50);
    check(!fourth.answered,"More than three frames were queued");
    await tell(worker,{type:"test-completion",hold:false});
    check(await fourth.status===0&&await as(4,()=>packet(3))===0,"The fourth frame failed");
    await tell(worker,{type:"test-completion",hold:true});
    for(let i=0;i<3;i++) check(await as(4,()=>batch(frame))===0,"A frame failed");
    check(await as(4,()=>batch([buffer(1,8)]))===0,"A batch without a picture waited for the pictures");
    // The bound on writes the browser has yet to run is one for all programs.
    const megabyte=960*1024,write=id=>{const r=record(2,32+megabyte,id);r.v.setUint32(24,32,true);r.v.setUint32(28,megabyte,true);return r;};
    const writers=[2,3];
    check(await as(2,()=>batch([buffer(7,8,megabyte)]))===0&&await as(3,()=>batch([buffer(7,8,megabyte)]))===0,"Write buffers failed");
    let written=0;
    const waiting=[];
    while(waiting.length<writers.length) for(const scope of writers.filter(scope=>!waiting.some(w=>w.scope===scope))) {
      const writing=asked(scope,()=>batch([write(7)]));
      await Promise.race([writing.status,sleep(500)]);
      if(writing.answered)written+=megabyte;else waiting.push({scope,...writing});
      check(written<=130*1024*1024,"Programs together wrote past the bound of one");
    }
    check(written>=126*1024*1024,`Writes waited after ${written>>20} MiB`);
    await tell(worker,{type:"test-completion",hold:false});
    for(const {status} of waiting) check(await status===0,"A write that waited failed");
    for(const scope of [2,3,4,1+slots]) check(await as(scope,()=>packet(5))===0,"Scope close failed");
    return {compileBeside:true,ownErrors:true,endWhileCompiling:true,framesBeside:true,writesBoundTogether:written>>20};
  } finally {worker.terminate();}
}

// Every slot's program draws, all at once, each its own picture; one more is refused; and what they
// queue together is bounded.
export async function gpuManyProgramsProof() {
  const {DOLLY_ERRNO:E}=await import("../../page/process-constants.mjs");
  const {worker,memory,mailbox,packet,record,batch,send,setScope}=await gpuFixture(new URL("./gpu-retirement-worker.mjs",import.meta.url));
  const as=(scope,make)=>{setScope(scope);return send(make());};
  const all=Array.from({length:slots},(_,i)=>i+1),every=async(scopes,make,why)=>check((await Promise.all(scopes.map(scope=>as(scope,()=>make(scope))))).every(status=>status===0),why);
  let submitted=0;
  worker.addEventListener("message",({data})=>{if(data.type==="test-submit")submitted++;});
  try {
    await tell(worker,{type:"test-completion",hold:false});
    const offscreen=new Uint8Array(new Uint32Array([0,0,1,0]).buffer);
    await every(all,()=>packet(1,offscreen),"A program found no place on the card");
    check(await as(1+slots,()=>packet(1,offscreen))===E.EBUSY,"More programs than slots");
    const frame=scope=>{
      const pass=record(40,104,0);
      pass.v.setUint32(16,1,true);pass.v.setUint32(20,64,true);pass.v.setUint32(24,64,true);pass.v.setUint32(80,1,true);
      [0,scope/255,0,1].forEach((n,i)=>pass.v.setFloat32(88+i*4,n,true));
      return batch([pass,record(24,8),record(13,8)]);
    };
    for(let i=0;i<10;i++) await every(all,frame,"A program's frame failed");
    await every(all,()=>packet(3),"A program's WAIT failed");
    const read=new Uint8Array(24);new DataView(read.buffer).setBigUint64(16,4n,true);
    await every(all,()=>packet(4,read),"A program's frame was not read");
    for(const scope of all) {
      const green=new Uint8Array(memory,mailbox+(scope-1)*(64+256*1024)+64,4)[1];
      check(green===scope,`Program ${scope} shows ${green}`);
    }
    // Ten programs submit 64 times each while nothing completes.
    await every(all,()=>packet(3),"A second WAIT failed");
    const busy=all.slice(0,10),buffer=id=>{const r=record(1,32,id);r.v.setBigUint64(16,16n,true);r.v.setUint32(24,12,true);return r;};
    await every(busy,()=>batch([buffer(1),buffer(2)]),"Buffers failed");
    const copy=record(9,48,1);copy.v.setBigUint64(16,2n,true);copy.v.setBigUint64(40,16n,true);
    submitted=0;
    await tell(worker,{type:"test-completion",hold:true});
    const submitting=every(busy,()=>batch(Array.from({length:64},()=>[copy,record(13,8)]).flat()),"Submissions failed");
    while(submitted<512) await new Promise(resolve=>setTimeout(resolve,1));
    await new Promise(resolve=>setTimeout(resolve,50));
    check(submitted===512,`${submitted} submissions were queued together`);
    await tell(worker,{type:"test-completion",hold:false});
    await submitting;
    // The count comes by a message, the answers through shared memory.
    while(submitted<640) await new Promise(resolve=>setTimeout(resolve,1));
    await every(all,()=>packet(5),"A program's CLOSE failed");
    return {programs:slots,ownPictures:true,oneMoreRefused:true,submissionsBoundTogether:true};
  } finally {worker.terminate();}
}

// What a shader asks for with `enable`: where LIMITS reports the feature it does what it says, and
// elsewhere the shader is refused.
export async function gpuShaderFeaturesProof() {
  const {DOLLY_ERRNO:E}=await import("../../page/process-constants.mjs");
  const {worker,port,memory,mailbox,packet,record,batch,send}=await gpuFixture();
  const errors=[];
  port.onmessage=({data})=>{if(data.type==="status"&&data.error)errors.push(data.error);};
  const triangle="vec4f(f32((i%3u)&1u)*4.0-1.0,f32((i%3u)>>1u)*4.0-1.0,0.0,1.0)";
  const plain=`@vertex fn vertex(@builtin(vertex_index) i:u32)->@builtin(position) vec4f {return ${triangle};}\n`;
  const features={
    // The left half is clipped away.
    "clip-distances":{bit:8192n,vertices:3,row:[0,255],code:"enable clip_distances;\nstruct V {@builtin(position) at:vec4f,@builtin(clip_distances) clip:array<f32,1>}\n"+
      `@vertex fn vertex(@builtin(vertex_index) i:u32)->V {let at=${triangle};return V(at,array<f32,1>(at.x));}\n`+
      "@fragment fn fragment()->@location(0) vec4f {return vec4f(0,1,0,1);}"},
    // The second triangle, over the first, is primitive 1.
    "primitive-index":{bit:16384n,vertices:6,row:[255,255],code:"enable primitive_index;\n"+plain+
      "@fragment fn fragment(@builtin(primitive_index) n:u32)->@location(0) vec4f {return vec4f(0,f32(n),0,1);}"},
  };
  const text=new TextEncoder(),result={};
  try {
    check(await send(packet(1,new Uint8Array(new Uint32Array([0,0,1,0]).buffer)))===0,"Feature scope open failed");
    check(await send(packet(8))===0,"LIMITS failed");
    const granted=new DataView(memory,mailbox+64,8).getBigUint64(0,true);
    let id=1;
    for(const [name,{bit,vertices,row,code}] of Object.entries(features)) {
      const source=text.encode(code),shader=record(3,(24+source.length+7)&~7,id);
      shader.v.setUint32(16,source.length,true);shader.bytes.set(source,24);
      const pipeline=record(4,56,id+1);pipeline.v.setBigUint64(16,BigInt(id),true);pipeline.v.setUint32(32,6,true);pipeline.v.setUint32(36,8,true);
      pipeline.bytes.set(text.encode("vertexfragment"),40);
      const made=await send(batch([shader,pipeline]));
      if(!(granted&bit)) {
        check(made!==0,`${name}: not reported, and its shader was taken`);
        result[name]="not offered";id+=2;continue;
      }
      check(made===0,`${name}: its shader was refused: ${errors.join("; ")}`);
      const draw=record(7,64,id+1);[vertices,1,64,64].forEach((n,i)=>draw.v.setUint32(24+i*4,n,true));
      draw.v.setFloat32(52,1,true);draw.v.setUint32(56,1,true);
      check(await send(batch([draw,record(13,8)]))===0&&await send(packet(3))===0,`${name}: the draw failed`);
      const read=new Uint8Array(24);new DataView(read.buffer).setBigUint64(16,256n,true);
      check(await send(packet(4,read))===0,`${name}: the frame was not read`);
      const pixels=new Uint8Array(memory,mailbox+64,256),green=[pixels[1],pixels[63*4+1]];
      check(green.every((value,i)=>value===row[i]),`${name}: ${green} for ${row}`);
      result[name]="works";id+=2;
    }
    check(await send(packet(5))===0,"Feature scope close failed");
    return result;
  } finally {worker.terminate();}
}
