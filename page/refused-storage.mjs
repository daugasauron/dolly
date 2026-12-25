// A browser may refuse a site every kind of storage (its setting for cookies and site data). Each use then
// throws or rejects, with a name and words that differ by browser: this says it for a person instead.
export const inWords = error => error?.name === "SecurityError" || /The user denied permission/.test(error?.message)
  ? new Error("this browser keeps nothing for this site: its setting for cookies and site data refuses it", { cause: error }) : error;
