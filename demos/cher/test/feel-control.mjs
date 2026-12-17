// feel-control.html's Worker: the bar (345 by 20 pixels at y 200, ImGui's active title colour) at
// the left edge the page posts, drawn once a frame when it moved.
// The handler is set at once, the device made meanwhile: the page's first message is the canvas.
const ready = navigator.gpu.requestAdapter().then(adapter => adapter.requestDevice());
let device, canvas, context, pipeline, left = 100, moved = true;

const shader = `
@vertex fn corner(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
  let at = array(vec2f(-1, -1), vec2f(3, -1), vec2f(-1, 3));
  return vec4f(at[i], 0, 1);
}
@fragment fn colour() -> @location(0) vec4f { return vec4f(41.0 / 255, 74.0 / 255, 122.0 / 255, 1); }`;

function draw() {
  const encoder = device.createCommandEncoder();
  const pass = encoder.beginRenderPass({ colorAttachments: [{ view: context.getCurrentTexture().createView(),
    loadOp: "clear", storeOp: "store", clearValue: { r: 115 / 255, g: 140 / 255, b: 153 / 255, a: 1 } }] });
  const x = Math.max(0, Math.min(canvas.width - 1, Math.round(left)));
  pass.setPipeline(pipeline);
  pass.setScissorRect(x, 200, Math.max(1, Math.min(345, canvas.width - x)), 20);
  pass.draw(3);
  pass.end();
  device.queue.submit([encoder.finish()]);
}

function frame() {
  if (moved) {
    moved = false;
    draw();
  }
  requestAnimationFrame(frame);
}

onmessage = async ({ data }) => {
  if (data.canvas) {
    device = await ready;
    canvas = data.canvas;
    context = canvas.getContext("webgpu");
    const format = navigator.gpu.getPreferredCanvasFormat();
    context.configure({ device, format, alphaMode: "opaque" });
    const module = device.createShaderModule({ code: shader });
    pipeline = device.createRenderPipeline({ layout: "auto", vertex: { module, entryPoint: "corner" },
      fragment: { module, entryPoint: "colour", targets: [{ format }] } });
    requestAnimationFrame(frame);
    postMessage("ready");
    return;
  }
  left = data.left;
  moved = true;
};
