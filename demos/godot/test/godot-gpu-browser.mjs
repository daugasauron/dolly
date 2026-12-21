// Godot's RenderingDevice on gpu@0, on a real adapter, on the private X display DISPLAY names:
// Chrome on Vulkan, or the installed Firefox (docs/gpu.md). A 2D scene on the Mobile renderer
// (godot), a 3D scene with a sky, light and shadow on Mobile (godot-editor running it) and on
// Forward+ (godot), the same scene with Forward+'s effects on (SSR, SSAO, SSIL, glow, volumetric
// fog, depth of field, FSR 1 scaling), and the editor itself each read their own frame back, as
// Firefox under Xvfb shows no WebGPU canvas; the Project Manager draws on gpu@0 and opens the 3D
// project in the editor, which takes its place; the editor runs the 2D project (F5), whose window
// takes the page until it quits; Truck Town's menu, its cars turning in 3D
// viewports, runs 600 frames; Lantern Drift flies a run by itself, through its rings of light.
// Usage: [DOLLY_BROWSER=firefox] node demos/godot/test/godot-gpu-browser.mjs
import assert from "node:assert/strict";
import { chromium } from "playwright-core";
import { composed, launchInstalledFirefox } from "../../../test/browser.mjs";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { browsers } from "../../browsers.mjs";
import { writeCommand } from "../../browser.mjs";

const mobile = '[rendering]\nrenderer/rendering_method="mobile"\n';
// The 2D scene of godot-browser.mjs, on the Mobile renderer.
const scene2d = {
  "project.godot": `config_version=5\n[application]\nrun/main_scene="res://main.tscn"\n[display]\nwindow/size/viewport_width=640\nwindow/size/viewport_height=360\n${mobile}`,
  ".godot/global_script_class_cache.cfg": "list=[]\n",
  "main.tscn": `[gd_scene format=3]
[ext_resource type="Script" path="res://main.gd" id="1"]
[node name="Main" type="Node2D"]
script = ExtResource("1")
[node name="Background" type="ColorRect" parent="."]
offset_right = 640.0
offset_bottom = 360.0
color = Color(0.1, 0.2, 0.4, 1)
[node name="Sprite" type="Sprite2D" parent="."]
position = Vector2(320, 180)
scale = Vector2(2, 2)
[node name="Label" type="Label" parent="."]
offset_left = 20.0
offset_top = 20.0
`,
  "main.gd": `extends Node2D

var frames := 0
var started := 0

func _ready() -> void:
    var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
    for y in 64:
        for x in 64:
            image.set_pixel(x, y, Color(x / 63.0, y / 63.0, 0.5))
    $Sprite.texture = ImageTexture.create_from_image(image)
    print("ADAPTER ", RenderingServer.get_video_adapter_name())
    print("DEBUGGER ", EngineDebugger.is_active())

func _process(_delta: float) -> void:
    frames += 1
    $Label.text = "frame %d" % frames
    if frames == 60:
        started = Time.get_ticks_msec()
    if frames == 300:
        print("FPS ", snappedf(240 / ((Time.get_ticks_msec() - started) / 1000.0), 0.1))
        var frame := get_viewport().get_texture().get_image()
        print("BACKGROUND ", frame.get_pixel(5, 5).to_html(false))
        print("SPRITE ", frame.get_pixel(320, 180).to_html(false))
        var text := 0
        for y in range(20, 45):
            for x in range(20, 120):
                if frame.get_pixel(x, y).r > 0.6:
                    text += 1
        print("LABEL ", text)
        get_tree().quit()
`,
};
// A box on a floor under a procedural sky, lit by a sun whose shadow falls on the box's side
// the camera sees: Mobile's shadow atlas is compared and filtered. The editor opens it with a
// plugin that reads the editor's frame back.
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
`,
  "main.gd": `extends Node3D

var frames := 0
var started := 0

func _ready() -> void:
    $Camera.look_at_from_position(Vector3(3, 2.5, 4), Vector3(0, 0, 0))
    $Sun.rotation_degrees = Vector3(-50, -60, 0)
    print("ADAPTER ", RenderingServer.get_video_adapter_name(), " ", RenderingServer.get_current_rendering_method())

func _process(_delta: float) -> void:
    frames += 1
    if frames == 60:
        started = Time.get_ticks_msec()
    if frames == 300:
        print("FPS ", snappedf(240 / ((Time.get_ticks_msec() - started) / 1000.0), 0.1))
        var frame := get_viewport().get_texture().get_image()
        var camera: Camera3D = $Camera
        var at := func(point: Vector3) -> String:
            return frame.get_pixelv(Vector2i(camera.unproject_position(point))).to_html(false)
        print("SKY ", frame.get_pixel(320, 10).to_html(false))
        print("BOX ", at.call(Vector3(0, 0.3, 0)))
        print("FLOOR ", at.call(Vector3(2.5, -0.5, 2.5)))
        print("SHADOW ", at.call(Vector3(0.9, -0.5, -0.2)))
        get_tree().quit()
`,
  "addons/check/plugin.cfg": `[plugin]\nname="check"\ndescription="Reads the editor's frame back"\nauthor="Dolly"\nversion="1"\nscript="plugin.gd"\n`,
  "addons/check/plugin.gd": `@tool
extends EditorPlugin

var frames := 0

func _process(_delta: float) -> void:
    frames += 1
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
    EditorInterface.get_base_control().get_tree().quit()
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
    for (const [project, files] of [["scene2d", scene2d], ["scene3d", scene3d], ["effects", sceneEffects]]) {
      for (const [file, text] of Object.entries(files)) {
        await run(`mkdir -p $(dirname /tmp/${project}/${file})`);
        await run(writeCommand(`/tmp/${project}/${file}`, text));
      }
    }
    // Each prints what the checks read, and gpu@0 refused no batch of its.
    await run("godot --path /tmp/scene2d > /tmp/scene2d.out 2>&1");
    await run("godot-editor --path /tmp/scene3d > /tmp/scene3d.out 2>&1");
    await run("godot --rendering-method forward_plus --path /tmp/scene3d > /tmp/forward.out 2>&1");
    await run("godot --path /tmp/effects > /tmp/effects.out 2>&1");
    await run("godot-editor -e --windowed --resolution 1152x648 --path /tmp/scene3d > /tmp/editor.out 2>&1");
    await run("truck-town --quit-after 600 > /tmp/truck.out 2>&1");
    await run("lantern-drift -- --autopilot 20 > /tmp/drift.out 2>&1");
    await run("airtime-godot -- --autopilot 25 > /tmp/airtime.out 2>&1");
    await run("! grep -q 'refused a batch' /tmp/scene2d.out /tmp/scene3d.out /tmp/forward.out /tmp/effects.out /tmp/editor.out /tmp/truck.out /tmp/drift.out /tmp/airtime.out");

    const lines2d = await output("/tmp/scene2d.out | grep -E '^(ADAPTER|FPS|BACKGROUND|SPRITE|LABEL) '");
    assert.match(lines2d, /^ADAPTER WebGPU$/m);
    near(color(lines2d, "BACKGROUND"), [0x19, 0x33, 0x66], "the background");
    near(color(lines2d, "SPRITE"), [0x80, 0x80, 0x7f], "the sprite's middle");
    assert.ok(Number(lines2d.match(/^LABEL (\d+)$/m)?.[1]) > 100, "the label's text is drawn");

    const scenes3d = [];
    for (const [file, method] of [["scene3d", "mobile"], ["forward", "forward_plus"]]) {
      const lines = await output(`/tmp/${file}.out | grep -E '^(ADAPTER|FPS|SKY|BOX|FLOOR|SHADOW) '`);
      assert.match(lines, new RegExp(`^ADAPTER WebGPU ${method}$`, "m"));
      near(color(lines, "SKY"), [0x88, 0x91, 0x9c], `${method}'s sky`);
      near(color(lines, "BOX"), [0xcb, 0x2c, 0x30], `${method}'s box`);
      near(color(lines, "FLOOR"), [0xbc, 0xc1, 0xc8], `${method}'s lit floor`);
      near(color(lines, "SHADOW"), [0x52, 0x5e, 0x6e], `${method}'s shadow`);
      scenes3d.push(lines);
    }
    // Under fog and glow the box stays red, and SSR mirrors the sky in the floor (both browsers).
    const effects = await output("/tmp/effects.out | grep -E '^(ADAPTER|FPS|BOX|FLOOR) '");
    assert.match(effects, /^ADAPTER WebGPU forward_plus$/m);
    near(color(effects, "BOX"), [0xc5, 0x3b, 0x3d], "the box under the effects");
    near(color(effects, "FLOOR"), [0x62, 0x73, 0x8a], "the mirror floor");
    scenes3d.push(effects);

    // The Project Manager (no arguments) lists the 3D project first; Ctrl+E edits it until the
    // editor has taken the Project Manager's process and surface, at the page's size.
    await run("mkdir -p ~/.local/share/godot && printf '[/tmp/scene3d]\\n\\nfavorite=false\\n' > ~/.local/share/godot/projects.cfg");
    const manager = page.evaluate(text => __dolly.submit(text), "godot-editor > /tmp/manager.out 2>&1");
    await page.waitForFunction(() => __dolly.gpu?.active, null, { polling: 200, timeout: 180_000 });
    const managerSize = await page.evaluate(() => [__dolly.gpu.width, __dolly.gpu.height]);
    assert.ok(managerSize[0] < 1600, `the Project Manager draws its own window on gpu@0: ${managerSize}`);
    while (await page.evaluate(width => __dolly.gpu.active && __dolly.gpu.width === width, managerSize[0])) {
      await page.keyboard.press("Control+e");
      await new Promise(resolve => setTimeout(resolve, 2000));
    }
    assert.equal(await manager, 0);
    await run("! grep -q 'refused a batch' /tmp/manager.out");
    const opened = await output("/tmp/manager.out | grep '^EDITOR '");
    const [, openedRed, openedLight] = opened.match(/^EDITOR \d+x\d+ red (\d+) light (\d+)$/m) ?? [];
    assert.ok(Number(openedRed) > 1000 && Number(openedLight) > 40, `the editor the Project Manager opened draws: ${opened}`);

    // Its autopilot takes rings, and its frame has the lit sky and the glowing rings.
    const drift = await output("/tmp/drift.out | grep '^DRIFT '");
    assert.match(drift, /^DRIFT adapter WebGPU forward_plus$/m);
    const [, rings] = drift.match(/^DRIFT seconds [\d.]+ frames \d+ fps [\d.]+ rings (\d+) /m) ?? [];
    const [, bright, warm] = drift.match(/^DRIFT frame \d+x\d+ bright (\d+) warm (\d+)$/m) ?? [];
    assert.ok(Number(rings) >= 4 && Number(bright) > 50 && Number(warm) > 5000, `Lantern Drift flies and draws: ${drift}`);
    // Airtime's autopilot strafes on Airtime's movement: the run reaches past the first sections
    // with few falls, and the frame draws the foundry.
    const airtime = await output("/tmp/airtime.out | grep '^AIRTIME '");
    assert.match(airtime, /^AIRTIME adapter WebGPU forward_plus$/m);
    const [, falls, pad] = airtime.match(/^AIRTIME seconds [\d.]+ frames \d+ fps [\d.]+ ticks \d+ jumps \d+ falls (\d+) pad (\d+) /m) ?? [];
    const [, lit, metal] = airtime.match(/^AIRTIME frame \d+x\d+ bright (\d+) warm (\d+)$/m) ?? [];
    assert.ok(Number(falls) <= 2 && Number(pad) >= 16 && Number(lit) > 50 && Number(metal) > 2000, `Airtime runs and draws: ${airtime}`);

    // The editor runs the 2D project (F5): the game's 640 by 360 window takes the page over the
    // editor's, it reaches the editor's debugger over a local socket, its output goes where the
    // editor's does, and the editor has the page back when the game quits after its 300 frames.
    const editing = page.evaluate(text => __dolly.submit(text), "godot-editor -e --path /tmp/scene2d > /tmp/run.out 2>&1");
    // A failure below closes the browser under it: its error is the failure's, not this one's.
    editing.catch(() => {});
    await page.waitForFunction(() => __dolly.gpu?.active && __dolly.gpu.width > 1000, null, { polling: 200, timeout: 180_000 });
    const editorWidth = await page.evaluate(() => __dolly.gpu.width);
    // The editor's Ctrl+C is Copy (it clears ISIG while it has the page); Ctrl+Q quits it. An
    // editor that still counts its game as running first asks whether to stop it, and Enter
    // answers Stop & Quit: it hears from its debugger that the game ended a moment after the
    // game's window has gone, and a key pressed in between may reach the game, which holds the
    // page's keys until it ends (round 16e, Chromium; round 21, Firefox). Each, in turn, while
    // the editor runs.
    const quit = async seconds => {
      const started = performance.now();
      for (let press = 0; await page.evaluate(() => __dolly.gpu.active); press++) {
        if (performance.now() - started > seconds * 1000) return false;
        await page.keyboard.press(press % 2 ? "Enter" : "Control+q");
        await new Promise(resolve => setTimeout(resolve, 3000));
      }
      return true;
    };
    // gpu@0's frames over 5 s: whether the editor still draws.
    const drawing = async () => {
      const frames = () => page.evaluate(() => __dolly.gpu.stats?.frames ?? 0), before = await frames();
      await new Promise(resolve => setTimeout(resolve, 5000));
      return `the editor drew ${await frames() - before} frames in 5 s`;
    };
    // F5 until the game's window shows, for two minutes at most, each press watched for 3 s: a
    // game's 300 frames drawn faster than the page shows them came and went between two looks 3 s
    // apart (round 16d, Firefox at 177 frames a second: the editor ran it again and again). Then
    // the editor's output says why it did not run it (round 10i, Firefox: 25 minutes of F5 and no
    // game); an editor that does not quit keeps the shell.
    const gameShown = () => page.waitForFunction(() => __dolly.gpu.width === 640, null, { polling: 100, timeout: 3000 })
      .then(() => true, error => { if (error.name === "TimeoutError") return false; throw error; });
    for (const started = performance.now(); !await gameShown();) {
      if (performance.now() - started > 120_000) {
        const drew = await drawing();
        if (!await quit(60)) throw new Error(`the editor did not run the 2D game in two minutes, nor quit in one; ${drew}`);
        await editing;
        throw new Error(`the editor did not run the 2D game in two minutes; ${drew}; its output:\n${await output("/tmp/run.out | tail -40")}`);
      }
      await page.keyboard.press("F5");
    }
    await page.waitForFunction(width => __dolly.gpu.active && __dolly.gpu.width === width, editorWidth, { polling: 200, timeout: 180_000 });
    // The page as the editor left it, when it does not quit in a minute (round 16e, Chromium:
    // Ctrl+Q for 20 minutes, to the test's deadline).
    if (!await quit(60)) {
      const drew = await drawing(), shot = `build/godot-editor-quit-${name}.png`;
      await page.screenshot({ path: shot });
      throw new Error(`the editor did not quit in a minute after the game; ${drew}; ${shot}`);
    }
    assert.equal(await editing, 0);
    const ran = await output("/tmp/run.out | grep -E '^(ADAPTER|LABEL|DEBUGGER) '");
    assert.match(ran, /^ADAPTER WebGPU$/m, `the game the editor ran printed: ${ran}`);
    assert.match(ran, /^DEBUGGER true$/m, `the game the editor ran reached its debugger: ${ran}`);
    assert.ok(Number(ran.match(/^LABEL (\d+)$/m)?.[1]) > 100, `the game the editor ran drew its label: ${ran}`);

    const editor = await output("/tmp/editor.out | grep '^EDITOR '");
    const [, red, light] = editor.match(/^EDITOR 1152x648 red (\d+) light (\d+)$/m) ?? [];
    assert.ok(Number(red) > 1000 && Number(light) > 40, `the editor draws its 3D view and text: ${editor}`);
    assert.equal(await page.evaluate(() => __dolly.gpu.isFallbackAdapter), false);
    assert.deepEqual(errors, []);
    for (const line of [lines2d, ...scenes3d].join("\n").split("\n").filter(line => line.startsWith("FPS"))) console.log(name, line);
    console.log(name, drift.match(/^DRIFT seconds .*$/m)?.[0]);
    console.log(`godot-gpu: ${name} passed`);
  } finally {
    clearTimeout(deadline);
    await browser.close();
    await server.close();
  }
}
