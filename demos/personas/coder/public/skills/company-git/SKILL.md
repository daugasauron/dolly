---
name: company-git
description: Corp's Git server - clone a company repository, branch, commit and push. Use it for any work on Corp's code.
---
Corp's repositories are at http://git.corp.localhost:9100/NAME.git, NAME being a task's `repo`:

    cd /workspace && git clone http://git.corp.localhost:9100/NAME.git

**Before you change any code, read the engineering wiki's development practices (the
company-wiki skill) and follow them**: how a branch is named, what a commit says, when the
developer reviews, which tests run, and how and when to push. The server refuses pushes to
`main`.

Your Git identity is set: Pi <pi@corp.example>.
