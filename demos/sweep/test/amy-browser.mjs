// This demo's packages, each installed alone into the house of windows (demos/shakira), which declares the aretha@0 they need, and used (amy-cases.json).
import { amyCases } from "../../../test/amy-sessions.mjs";

await amyCases(new URL("./amy-cases.json", import.meta.url));
