// The workers probe's module Worker: an import and an answer.
import { value } from "./module.mjs";
onmessage = () => postMessage(`module Worker ran: ${value}`);
