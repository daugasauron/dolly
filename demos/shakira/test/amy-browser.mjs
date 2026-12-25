// This demo's package, installed alone into a default session and looked at (amy-cases.json).
import { amyCases } from "../../../test/amy-sessions.mjs";

await amyCases(new URL("./amy-cases.json", import.meta.url));
