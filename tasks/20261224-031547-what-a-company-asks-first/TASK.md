# Which browsers, how large, and what stays on the computer: three questions the documents do not answer in one place

- STATUS: OPEN
- PRIORITY: 140
- TAGS: audit,docs,npm,security

## State

Found by looking for each answer in README.md, docs/ and menu.html, 24 December 2026, at main 069e5a4c0 and on round/0.1.12 (edf841846), whose new docs/company.md answers much. Sizes measured from the 0.1.11 packages. Nothing is changed.

## The finding

| Question | On main | On the round |
| --- | --- | --- |
| Does anything go to Dolly's makers? | not said | answered, company.md step 1 |
| What may leave the browser? | http.md, for whoever finds it. The guide's row for `http` does not say that a page which gives `http@0` and no policy admits every address | the same row; company.md is right for its own page |
| What is stored, where, how long? | sessions.md: a save, "in this browser", IndexedDB | company.md: unencrypted, until the site's data is cleared. That more than saves is kept is nowhere: the runtime (Cache Storage), an image's packs and built images (the origin's file system) |
| How large? | nowhere | nowhere |
| Which browsers? | nowhere; WebKit on iOS is named only for its small memory, which reads as if it worked | "was used in Chrome and Firefox", under what has been tried. Safari, iPhone and Edge: no word |
| What does an update do to saved work? | sessions.md: a later version does not list it. npm.md, "Updating", gives three commands and no warning | answered in company.md, "Upgrading"; npm.md's "Updating" still has no warning |
| Must it be https? | nowhere | company.md step 8 only |

Sizes, for the answer: image `default` 14 MiB, 5.7 MiB to fetch; `pi-minimal` 93 and 26; `python-data` 274 and 74; a project's site with Pi, git, python and nvim is a folder of 90 MB, its `node_modules` 135 MB.

What it costs: company.md is written for an agent that builds the Pi workspace. Somebody who only wants to know whether to try it, or embeds an image of their own, does not look there. And a site's owner who follows npm.md's "Updating" puts everybody's saved work out of sight without having been told.

## Ways to reconcile

1. (Recommended) A short section "Before you use it" in docs/embedding.md, which is also the npm package's README: the seven answers in a table, a line each, linking to company.md for more; and one sentence in npm.md's "Updating". Browsers with what was really tried, "not tried" included. Text only, rebuilds nothing.
2. The same in README.md. More people see it; but it is one more place that ages.

## Done when

Each of the seven questions has one answer that can be found from README.md in two clicks, and the browsers named are those the release's tests ran in.
