---
name: show-a-page
description: Show the user a page in the browser, such as a report, a plan, a table or a form. Read it when the user asks to see, show or make a page.
---

Call the `show_html` tool with the whole document in `html`. The page opens over the terminal, and the call
returns when the user closes it.

- Use headings, paragraphs, lists, tables, `pre` and `details`: `<h1>Plan</h1><table><tr><th>Day</th>...`.
- It has its own look. `style`, `class`, scripts, images and links are left out, so do not write them.
- Ask something with a `<form>`: inputs, selects and a `<button>`; the call returns what the user filled in.
- To keep the page too, `write` it to /workspace/NAME.html.
- To give the user a file, call the `download` tool with its path.
