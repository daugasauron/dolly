---
name: github
description: The team's repositories on GitHub - clone, push a branch, open a pull request, read and answer its comments. Read it before you clone or push.
---

The organisation is `acme`. The gateway signs in for you; send no key.

- Clone: `cd /workspace && git clone http://127.0.0.1:9120/git/acme/orders-service.git`. `main` takes no push: push a branch.
- `G=http://127.0.0.1:9120/github/repos/acme/orders-service`. Open pull requests: `curl -sS "$G/pulls?state=open"`; one: `$G/pulls/7`.
- Open one for a branch you pushed:

      python3 -c 'import json,sys; print(json.dumps({"title": sys.argv[1], "head": sys.argv[2], "base": "main", "body": sys.stdin.read()}))' \
        'ORD-140: Answer 405 for GET /quote' fix/ord-140-get-quote < body.md > /tmp/pr.json
      curl -sS --fail-with-body -X POST -H 'Content-Type: application/json' --data-binary @/tmp/pr.json $G/pulls

  The answer's `html_url` is what the person opens. 422 means the branch is not pushed, or already has one.
- Its conversation: `$G/issues/7/comments`, read with GET, answered with POST and `{"body": "..."}`.

Merging, approving and settings are not allowed here: that is the person's, on GitHub.
