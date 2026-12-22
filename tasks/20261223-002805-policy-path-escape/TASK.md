# A path rule let the sandbox out of its prefix on Java servers

- STATUS: OPEN
- PRIORITY: 100
- TAGS: security,http,0.1.12

- In 0.1.11 and earlier, an `HTTP` row for a path prefix (`/wiki/*`) admitted `/wiki/..;/admin`. Tomcat drops a segment's
  `;parameters` before it resolves `..`, so it serves `/admin`; the browser's URL parser sees no dot segment. Jira and
  Confluence run on Tomcat. Found by swarm agent 05.
- Shown on a real Tomcat 9.0.125 with the page's own policy code in Node: the released code reads an admin page outside
  the prefix, the fix refuses it, 10 of 10. Not tried in a browser, nor on Jira or Confluence themselves.
- What it does not break: the origin, the method and the credential's own rights still hold; only the path's limit falls.
- Fixed in `page/http-policy.mjs` (swarm/company-policy-path, merged on main): page side only, no image is rebuilt.
- Left: a browser test against such a server, the other server families' path oddities, the release that carries it, and the
  release note for those on 0.1.11 (do not rely on a path prefix on a Java server; limit the key instead).
