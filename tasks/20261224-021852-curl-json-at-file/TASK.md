# `curl --json @file` sends the text "@file" instead of the file

- STATUS: OPEN
- PRIORITY: 200
- TAGS: audit,commands,network,bug,compatibility

## State
Found by reading, 24 December 2026, at main e65e5edec; not run. The round branch does not touch it.

## The finding
`programs/commands/curl.c:248-261` takes `--json VALUE` and appends the value as it is. The branch above it, for
`-d`, `--data` and `--data-binary` (lines 227-247), reads the file named after `@`, or standard input for `@-`.
In curl `--json` is `--data-binary` with two headers, so `--json @body.json` and `--json @-` send the file.
Dolly's sends the ten letters `@body.json` with `Content-Type: application/json`. The server answers 400 about
malformed JSON, which points the user at the body, not at curl; a server that accepts anything stores it.

Two smaller differences in the same lines:
- Several `--json` are joined with `&` by `append_data`; curl joins them with nothing.
- The two headers are appended without looking for the user's own, so
  `-H 'Content-Type: application/vnd.api+json' --json ...` sends the header twice. Curl leaves its own out.

`--json @-` is how an agent posts a here-document to an API, and `--help` offers `--json JSON` without saying
that `@` is not read.

What curl does not have fails by name and is no finding: `-G`, `--data-urlencode`, `-F`, `-T`, `--retry`,
`--connect-timeout`. `--retry` and `--connect-timeout` are in most install scripts, so they are worth taking when
the file is open.

## Ways to reconcile
Recommended: `--json` goes through the branch of `--data-binary` and sets a flag; after the options are read,
the headers are added if the user gave none of that name. It takes away more lines than it adds.
`Dollyfile-curl` and what installs it rebuild, not the seed.

## Done when
`printf '{"a":1}' | curl --json @- URL` posts those seven bytes, and a test with a file, standard input and the
user's own `Content-Type` holds.
