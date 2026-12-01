# libc-test

musl's own libc tests ([libc-test](https://repo.or.cz/libc-test.git), pinned in
[`source-pins.sh`](source-pins.sh)), built inside Dolly by their Makefile and run
in a session: the measure of Dolly's libc.

```mermaid
flowchart LR
  S["libc-test source<br/>(pinned commit)"] --> B["Dollyfile-libc-test<br/>make, twice:<br/>as written, -pthread"]
  B --> R["libc-test<br/>each program under timeout"]
  R --> D{"diff with<br/>expected.txt"}
```

- `libc-test`: musl's libc tests, built in Dolly, run by `libc-test`
- [`Dollyfile-libc-test`](Dollyfile-libc-test): the image; `libc-test` prints
  `STATUS VARIANT PROGRAM` for every program.
- [`expected.txt`](expected.txt): what today's libc gives; a libc change that fixes
  or breaks a test changes it.
- [`test/libc-test-browser.mjs`](test/libc-test-browser.mjs): the image's output
  equals the list, in Chromium and Firefox.
