// The name by which the front page's Dolly asks for one of the page's links (href@0): from its address there.
export const linkName = href => href.replace(/^https?:\/\/|^\.\//, "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(-32).replace(/^-/, "");
