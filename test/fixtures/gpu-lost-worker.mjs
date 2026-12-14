import "../../host/gpu/worker.mjs";

// The provider's newest device, which a "test-lose" message destroys, as a browser loses one.
let newest;
const requestDevice=GPUAdapter.prototype.requestDevice;
GPUAdapter.prototype.requestDevice=async function(...args) { return newest=await requestDevice.apply(this,args); };
self.addEventListener("message",({data})=>{if(data.type==="test-lose")newest.destroy();});
