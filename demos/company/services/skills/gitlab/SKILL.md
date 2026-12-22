---
name: gitlab
description: The company's GitLab - list and read issues, merge requests, pipelines and job logs, comment, and open a merge request. For code itself, clone with git.
---
Read the services skill first. Name a project by its number (`42` here), never `group%2Fname`: the page
refuses `%2F`. Read files from a clone for the same reason.

    ask gitlab projects/42 | jq -r '.path_with_namespace, .default_branch'
    ask gitlab projects/42/issues state=opened per_page=30 | jq -r '.[] | "#\(.iid) \(.title)"'
    ask gitlab projects/42/issues/12 | jq -r '.title, .state, .description'
    ask gitlab projects/42/issues/12/notes sort=asc | jq -r '.[] | select(.system | not) | "\(.author.username): \(.body)"'
    ask gitlab projects/42/merge_requests state=opened | jq -r '.[] | "!\(.iid) \(.title) (\(.source_branch))"'
    ask gitlab projects/42/merge_requests/7/diffs | jq -r '.[] | "\(.new_path)\n\(.diff)"'
    ask gitlab projects/42/pipelines ref=fix-rounding per_page=1 | jq -r '.[] | "\(.id) \(.status)"'
    ask gitlab projects/42/pipelines/901/jobs | jq -r '.[] | "\(.id) \(.name) \(.status)"'
    ask gitlab projects/42/jobs/5005/trace | tail -n 60

With the person's yes:

    ask gitlab POST projects/42/issues/12/notes body@=comment.md | jq -r .id
    ask gitlab POST projects/42/merge_requests title='Round prices half up' source_branch=fix-rounding target_branch=main description@=pull.md | jq -r .web_url

A line of a comment that starts with `/` is a command to GitLab (`/close`, `/assign`): start none so.
Push the branch before you open its merge request.
