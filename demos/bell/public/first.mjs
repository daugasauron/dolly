// The bell of the first picture rings at once, before the sandbox is there: its tones and what a blow wakes at each place were reckoned
// by the same programs (demos/bell/first.py), and are added up here as voice.c does.
const picture = document.getElementById("start"), RATE = 48000, LASTS = 7;
const form = matchMedia("(orientation: portrait)").matches ? "upright" : "wide", [WIDTH, HEIGHT, SIDE] = form === "wide" ? [16, 9, 1] : [9, 16, 0.5];
picture.style.objectPosition = `${SIDE * 100}% 50%`; // The wide one has the bell on its right.
picture.src = `./${form}.webp`;
const first = fetch(`./${form}.bin`).then(answer => answer.arrayBuffer());
let ear;
export function mark(event) {
  const ring = document.createElement("i");
  ring.className = "blow";
  ring.style.cssText = `left:${event.clientX}px;top:${event.clientY}px`;
  ring.addEventListener("animationend", () => ring.remove());
  document.body.append(ring);
}
async function strike(event) {
  if (!picture.src.endsWith(`/${form}.webp`)) return; // A later picture: main.mjs has it struck in the sandbox.
  ear ??= new AudioContext({ sampleRate: RATE });
  const bytes = await first, [columns, rows, count] = new Float32Array(bytes, 0, 3), tones = new Float32Array(bytes, 12, count * 5);
  const box = picture.getBoundingClientRect(), size = Math.max(box.width / WIDTH, box.height / HEIGHT);
  const column = Math.floor((event.clientX - (box.width - size * WIDTH) * SIDE) / size / WIDTH * columns), row = Math.floor(((event.clientY - box.height / 2) / size / HEIGHT + 0.5) * rows);
  if (column < 0 || row < 0 || column >= columns || row >= rows) return;
  const cell = new Int8Array(bytes, 12 + count * 20 + (row * columns + column) * (count + 1), count + 1);
  if (!cell[0]) return;
  mark(event);
  const sound = ear.createBuffer(2, RATE * LASTS, RATE), [left, right] = [sound.getChannelData(0), sound.getChannelData(1)];
  for (let tone = 0; tone < count; tone++) {
    const [hertz, seconds, l, r, scale] = tones.subarray(tone * 5), turn = 2 * Math.PI * hertz / RATE, fade = Math.exp(-6.91 / (seconds * RATE));
    // One tone: each sample from the two before it.
    const twice = 2 * fade * Math.cos(turn), square = fade * fade;
    for (let i = 0, one = 0, two = -cell[tone + 1] * scale * Math.sin(turn) / fade; i < left.length; i++) {
      const now = twice * one - square * two;
      left[i] += now * l;
      right[i] += now * r;
      two = one;
      one = now;
    }
  }
  for (let i = 1; i <= RATE; i++) left[left.length - i] *= i / RATE, right[right.length - i] *= i / RATE;
  const blow = new AudioBufferSourceNode(ear, { buffer: sound });
  blow.connect(ear.destination);
  blow.start();
}
picture.addEventListener("pointerdown", strike);
picture.draggable = false;
