# Typst as a package: documents and PDFs from markup

- STATUS: OPEN
- PRIORITY: 420
- TAGS: packages,building-block,0.1.11

The output side of documents: fast, single-binary typesetting from a simple markup to PDF (and PNG),
built with Dolly's Rust toolchain. An agent writes a .typ file and gets a finished PDF. The owner, 14
December: building blocks are the product.

Done when: `typst compile` runs from amy with its bundled fonts (and CJK fonts available); a browser
test compiles a document with a table, an image and Japanese text to a PDF that poppler reads back,
10 of 10 alone per browser; size and speed against native recorded here.
