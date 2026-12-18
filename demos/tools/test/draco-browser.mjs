// The draco package installed alone into a default session and used (draco-cases.json): a
// Draco-compressed glTF made plain by gltf-undraco.
import { amyCases } from "../../../test/amy-sessions.mjs";

await amyCases(new URL("./draco-cases.json", import.meta.url));
