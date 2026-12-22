// Godot's RenderingDevice on gpu@0, on a real adapter, on the private X display DISPLAY names:
// Chrome on Vulkan, or the installed Firefox (docs/gpu.md). A 3D scene with a sky, light and shadow
// and a sprite and a label over it, on Forward+ (godot), and with Forward+'s effects on (SSR, SSAO,
// SSIL, glow, volumetric fog, depth of field, FSR 1 scaling); then the Project Manager opens it in the
// editor, which takes its place and runs it on the Mobile renderer: the game's window takes the page
// until it quits, and the editor then takes a key. Each reads its own frame back, as Firefox under
// Xvfb shows no WebGPU canvas. Truck Town's menu, its cars turning in 3D viewports, draws; Lantern
// Drift and Airtime play by themselves.
// Usage: [DOLLY_BROWSER=firefox] node demos/godot/test/godot-gpu-browser.mjs
import assert from "node:assert/strict";
import { chromium } from "playwright-core";
import { composed, launchInstalledFirefox } from "../../../test/browser.mjs";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { browsers } from "../../browsers.mjs";
import { writeCommand } from "../../browser.mjs";

const mobile = '[rendering]\nrenderer/rendering_method="mobile"\n';
// A box on a floor under a procedural sky, lit by a sun whose shadow falls on the box's side
// the camera sees: Mobile's shadow atlas is compared and filtered. Over it a sprite, its texture
// made in the script, and a label on a background. The editor opens it with a plugin that reads
// the editor's frame back, runs the project and, once the game has ended, quits at a K.
const scene3d = {
  "project.godot": `config_version=5\n[application]\nrun/main_scene="res://main.tscn"\n[display]\nwindow/size/viewport_width=640\nwindow/size/viewport_height=360\n${mobile}[editor_plugins]\nenabled=PackedStringArray("res://addons/check/plugin.cfg")\n`,
  ".godot/global_script_class_cache.cfg": "list=[]\n",
  "main.tscn": `[gd_scene format=3]
[ext_resource type="Script" path="res://main.gd" id="1"]
[sub_resource type="BoxMesh" id="box"]
[sub_resource type="StandardMaterial3D" id="red"]
albedo_color = Color(0.8, 0.1, 0.1, 1)
[sub_resource type="PlaneMesh" id="plane"]
size = Vector2(12, 12)
[sub_resource type="ProceduralSkyMaterial" id="sky_material"]
[sub_resource type="Sky" id="sky"]
sky_material = SubResource("sky_material")
[sub_resource type="Environment" id="environment"]
background_mode = 2
sky = SubResource("sky")
[node name="Main" type="Node3D"]
script = ExtResource("1")
[node name="Environment" type="WorldEnvironment" parent="."]
environment = SubResource("environment")
[node name="Sun" type="DirectionalLight3D" parent="."]
shadow_enabled = true
[node name="Box" type="MeshInstance3D" parent="."]
mesh = SubResource("box")
surface_material_override/0 = SubResource("red")
[node name="Floor" type="MeshInstance3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.5, 0)
mesh = SubResource("plane")
[node name="Camera" type="Camera3D" parent="."]
[node name="Background" type="ColorRect" parent="."]
offset_right = 140.0
offset_bottom = 60.0
color = Color(0.1, 0.2, 0.4, 1)
[node name="Sprite" type="Sprite2D" parent="."]
position = Vector2(64, 296)
scale = Vector2(2, 2)
[node name="Label" type="Label" parent="."]
offset_left = 20.0
offset_top = 20.0
text = "Dolly 0123"
`,
  "main.gd": `extends Node3D

var frames := 0

func _ready() -> void:
    var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
    for y in 64:
        for x in 64:
            image.set_pixel(x, y, Color(x / 63.0, y / 63.0, 0.5))
    $Sprite.texture = ImageTexture.create_from_image(image)
    $Camera.look_at_from_position(Vector3(3, 2.5, 4), Vector3(0, 0, 0))
    $Sun.rotation_degrees = Vector3(-50, -60, 0)
    print("ADAPTER ", RenderingServer.get_video_adapter_name(), " ", RenderingServer.get_current_rendering_method())
    print("DEBUGGER ", EngineDebugger.is_active())

func _process(_delta: float) -> void:
    frames += 1
    if frames == 120:
        var frame := get_viewport().get_texture().get_image()
        var camera: Camera3D = $Camera
        var at := func(point: Vector3) -> String:
            return frame.get_pixelv(Vector2i(camera.unproject_position(point))).to_html(false)
        print("SKY ", frame.get_pixel(320, 10).to_html(false))
        print("BOX ", at.call(Vector3(0, 0.3, 0)))
        print("FLOOR ", at.call(Vector3(2.5, -0.5, 2.5)))
        print("SHADOW ", at.call(Vector3(0.9, -0.5, -0.2)))
        print("BACKGROUND ", frame.get_pixel(5, 5).to_html(false))
        print("SPRITE ", frame.get_pixel(64, 296).to_html(false))
        var text := 0
        for y in range(20, 45):
            for x in range(20, 120):
                if frame.get_pixel(x, y).r > 0.6:
                    text += 1
        print("LABEL ", text)
        get_tree().quit()
`,
  "addons/check/plugin.cfg": `[plugin]\nname="check"\ndescription="Reads the editor's frame back"\nauthor="Dolly"\nversion="1"\nscript="plugin.gd"\n`,
  "addons/check/plugin.gd": `@tool
extends EditorPlugin

var frames := 0
var ended := false

func _input(event: InputEvent) -> void:
    if ended and event is InputEventKey and event.pressed and event.keycode == KEY_K:
        print("KEY")
        get_tree().quit()

func _process(_delta: float) -> void:
    frames += 1
    ended = frames > 240 and not EditorInterface.is_playing_scene()
    if frames != 240:
        return
    var image := EditorInterface.get_base_control().get_viewport().get_texture().get_image()
    var red := 0
    var light := 0
    for y in range(0, image.get_height(), 2):
        for x in range(0, image.get_width(), 2):
            var c := image.get_pixel(x, y)
            if c.r > 0.5 and c.g < 0.25 and c.b < 0.25:
                red += 1
            if c.r > 0.8 and c.g > 0.8 and c.b > 0.8:
                light += 1
    print("EDITOR %dx%d red %d light %d" % [image.get_width(), image.get_height(), red, light])
    EditorInterface.play_main_scene()
`,
};
// The 3D scene with its effects on, and a mirror floor that SSR reflects the sky in.
const sceneEffects = {
  ...scene3d,
  "project.godot": `config_version=5\n[application]\nrun/main_scene="res://main.tscn"\n[display]\nwindow/size/viewport_width=640\nwindow/size/viewport_height=360\n[rendering]\nscaling_3d/mode=1\nscaling_3d/scale=0.77\n`,
  "main.tscn": scene3d["main.tscn"]
    .replace('[sub_resource type="PlaneMesh" id="plane"]', '[sub_resource type="StandardMaterial3D" id="mirror"]\nmetallic = 1.0\nroughness = 0.05\n[sub_resource type="PlaneMesh" id="plane"]')
    .replace("sky = SubResource(\"sky\")\n", "sky = SubResource(\"sky\")\nssr_enabled = true\nssao_enabled = true\nssil_enabled = true\nglow_enabled = true\nvolumetric_fog_enabled = true\nvolumetric_fog_density = 0.02\n[sub_resource type=\"CameraAttributesPractical\" id=\"attributes\"]\ndof_blur_far_enabled = true\ndof_blur_far_distance = 6.0\n")
    .replace('environment = SubResource("environment")\n', 'environment = SubResource("environment")\ncamera_attributes = SubResource("attributes")\n')
    .replace('mesh = SubResource("plane")\n', 'mesh = SubResource("plane")\nsurface_material_override/0 = SubResource("mirror")\n'),
};
const color = (lines, key) => {
  const hex = lines.match(new RegExp(`^${key} ([0-9a-f]{6})$`, "m"))?.[1];
  assert.ok(hex, `${key} is printed`);
  return [0, 2, 4].map(at => parseInt(hex.slice(at, at + 2), 16));
};
const near = (actual, expected, label) =>
  assert.ok(actual.every((value, i) => Math.abs(value - expected[i]) <= 3), `${label} is ${actual}, not ${expected}`);

for (const name of browsers) {
  assert.ok(["chromium", "firefox"].includes(name));
  const server = await startBrowserServer(new URL("../../..", import.meta.url).pathname, "system");
  const browser = name === "firefox"
    ? await launchInstalledFirefox()
    : await chromium.launch({ channel: "chrome", headless: false,
      args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] });
  const deadline = setTimeout(() => void browser.close(), 1_500_000);
  try {
    const page = await browser.newPage({ viewport: { width: 1600, height: 1000 } }), errors = [];
    page.setDefaultTimeout(0);
    page.on("pageerror", error => errors.push(error.message));
    // WebGPU's validation errors reach the page's console after their batch is answered.
    page.on("console", message => { if (message.text().startsWith("Dolly GPU:")) errors.push(message.text()); });
    const image = await composed(["gpu", "audio", "display", "input", "threads", "clipboard", "touch"], ["godot", "godot-editor", "truck-town", "lantern-drift", "airtime-godot"], { base: "system" });
    await image.setup(page);
    await page.goto(server.origin + image.path);
    await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 300_000 });
    await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
    const run = async command => assert.equal(await page.evaluate(text => __dolly.submit(text), command), 0, command);
    const output = async path => {
      await run(`clear; cat ${path}`);
      return page.evaluate(() => __dolly.visibleTerminalText());
    };
    for (const [project, files] of [["scene3d", scene3d], ["effects", sceneEffects]]) {
      for (const [file, text] of Object.entries(files)) {
        await run(`mkdir -p $(dirname /tmp/${project}/${file})`);
        await run(writeCommand(`/tmp/${project}/${file}`, text));
      }
    }
    // The Project Manager (no arguments) lists the 3D project first; Ctrl+E edits it until the
    // editor has taken the Project Manager's process and surface, at the page's size.
    await run("mkdir -p ~/.local/share/godot && printf '[/tmp/scene3d]\\n\\nfavorite=false\\n' > ~/.local/share/godot/projects.cfg");
    const manager = page.evaluate(text => __dolly.submit(text), "godot-editor > /tmp/manager.out 2>&1");
    // A failure below closes the browser under it: its error is the failure's, not this one's.
    manager.catch(() => {});
    await page.waitForFunction(() => __dolly.gpu?.active, null, { polling: 200, timeout: 180_000 });
    const managerWidth = await page.evaluate(() => __dolly.gpu.width);
    assert.ok(managerWidth < 1600, `the Project Manager draws its own window on gpu@0: ${managerWidth}`);
    const opened = () => page.waitForFunction(width => !__dolly.gpu.active || __dolly.gpu.width !== width, managerWidth, { polling: 100, timeout: 2000 })
      .then(() => true, error => { if (error.name === "TimeoutError") return false; throw error; });
    do await page.keyboard.press("Control+e"); while (!await opened());
    // The game's 640 by 360 window takes the page over the editor's, and the editor has it back
    // when the game quits: the editor then takes the K, pressed until it is heard, as the editor
    // hears from its debugger that the game ended a moment after the game's window has gone.
    await page.waitForFunction(() => __dolly.gpu.width === 640, null, { polling: 100, timeout: 180_000 });
    await page.waitForFunction(() => __dolly.gpu.active && __dolly.gpu.width > 1000, null, { polling: 200, timeout: 180_000 });
    for (const started = performance.now(); await page.evaluate(() => __dolly.gpu.active);) {
      assert.ok(performance.now() - started < 60_000, "the editor takes a key once its game has ended");
      await page.keyboard.press("k");
      await new Promise(resolve => setTimeout(resolve, 1000));
    }
    assert.equal(await manager, 0);
    const edited = await output("/tmp/manager.out | grep -E '^(EDITOR|DEBUGGER|KEY)'");
    const [, red, light] = edited.match(/^EDITOR \d+x\d+ red (\d+) light (\d+)$/m) ?? [];
    assert.ok(Number(red) > 1000 && Number(light) > 40, `the editor draws its 3D view and text: ${edited}`);
    assert.match(edited, /^DEBUGGER true$/m, `the game the editor ran reached its debugger: ${edited}`);
    assert.match(edited, /^KEY$/m, `the editor took the key: ${edited}`);

    // Each prints what the checks read, and gpu@0 refused no batch of its.
    await run("godot --rendering-method forward_plus --path /tmp/scene3d > /tmp/forward.out 2>&1");
    await run("godot --path /tmp/effects > /tmp/effects.out 2>&1");
    await run("truck-town --quit-after 120 > /tmp/truck.out 2>&1");
    await run("lantern-drift -- --autopilot 10 > /tmp/drift.out 2>&1");
    await run("airtime-godot -- --autopilot 12 > /tmp/airtime.out 2>&1");
    await run("! grep -q 'refused a batch' /tmp/manager.out /tmp/forward.out /tmp/effects.out /tmp/truck.out /tmp/drift.out /tmp/airtime.out");

    for (const [file, method, box, floor, shadow] of [["manager", "mobile", [0xcb, 0x2c, 0x30], [0xbc, 0xc1, 0xc8], [0x52, 0x5e, 0x6e]],
      ["forward", "forward_plus", [0xcb, 0x2f, 0x31], [0xbe, 0xc2, 0xc9], [0x53, 0x5e, 0x6f]]]) {
      const lines = await output(`/tmp/${file}.out | grep -E '^(ADAPTER|SKY|BOX|FLOOR|SHADOW|BACKGROUND|SPRITE|LABEL) '`);
      assert.match(lines, new RegExp(`^ADAPTER WebGPU ${method}$`, "m"));
      near(color(lines, "SKY"), [0x88, 0x91, 0x9c], `${method}'s sky`);
      near(color(lines, "BOX"), box, `${method}'s box`);
      near(color(lines, "FLOOR"), floor, `${method}'s lit floor`);
      near(color(lines, "SHADOW"), shadow, `${method}'s shadow`);
      near(color(lines, "BACKGROUND"), [0x19, 0x33, 0x66], `${method}'s background`);
      near(color(lines, "SPRITE"), [0x80, 0x80, 0x7f], `${method}'s sprite's middle`);
      assert.ok(Number(lines.match(/^LABEL (\d+)$/m)?.[1]) > 100, `${method}'s label's text is drawn`);
    }
    // Under fog and glow the box stays red, and SSR mirrors the sky in the floor (both browsers).
    const effects = await output("/tmp/effects.out | grep -E '^(ADAPTER|BOX|FLOOR) '");
    assert.match(effects, /^ADAPTER WebGPU forward_plus$/m);
    near(color(effects, "BOX"), [0xc5, 0x3b, 0x3d], "the box under the effects");
    near(color(effects, "FLOOR"), [0x62, 0x73, 0x8a], "the mirror floor");

    // Its autopilot takes rings, and its frame has the lit sky and the glowing rings.
    const drift = await output("/tmp/drift.out | grep '^DRIFT '");
    assert.match(drift, /^DRIFT adapter WebGPU forward_plus$/m);
    const [, rings] = drift.match(/^DRIFT seconds [\d.]+ frames \d+ fps [\d.]+ rings (\d+) /m) ?? [];
    const [, bright, warm] = drift.match(/^DRIFT frame \d+x\d+ bright (\d+) warm (\d+)$/m) ?? [];
    assert.ok(Number(rings) >= 2 && Number(bright) > 50 && Number(warm) > 5000, `Lantern Drift flies and draws: ${drift}`);
    // Airtime's autopilot strafes on Airtime's movement: the run reaches past the first sections
    // with few falls, and the frame draws the foundry.
    const airtime = await output("/tmp/airtime.out | grep '^AIRTIME '");
    assert.match(airtime, /^AIRTIME adapter WebGPU forward_plus$/m);
    const [, falls, pad] = airtime.match(/^AIRTIME seconds [\d.]+ frames \d+ fps [\d.]+ ticks \d+ jumps \d+ falls (\d+) pad (\d+) /m) ?? [];
    const [, lit, metal] = airtime.match(/^AIRTIME frame \d+x\d+ bright (\d+) warm (\d+)$/m) ?? [];
    assert.ok(Number(falls) <= 2 && Number(pad) >= 8 && Number(lit) > 50 && Number(metal) > 2000, `Airtime runs and draws: ${airtime}`);

    assert.equal(await page.evaluate(() => __dolly.gpu.isFallbackAdapter), false);
    assert.deepEqual(errors, []);
    console.log(name, ...[drift, airtime].flatMap(report => report.match(/^(?:DRIFT|AIRTIME) (?:seconds|frame) .*$/gm)));
    console.log(`godot-gpu: ${name} passed`);
  } finally {
    clearTimeout(deadline);
    await browser.close();
    await server.close();
  }
}
