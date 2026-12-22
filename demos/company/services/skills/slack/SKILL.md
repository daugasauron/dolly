---
name: slack
description: The company's Slack - read the channels this workspace's bot was invited to, follow a thread, post a message. Use it for what people agreed and to tell a channel about finished work.
---
Read the services skill first. Channels are named by ID, users too (`U024BE7LH`).

    ask slack conversations.list exclude_archived:=true limit:=200 | jq -r '.channels[] | select(.is_member) | "\(.id) \(.name)"'
    ask slack conversations.history channel=C024BE91L limit:=50 | jq -r '.messages | reverse[] | "\(.ts) \(.user // .username): \(.text)"'
    ask slack conversations.replies channel=C024BE91L ts=1766361600.000100 | jq -r '.messages[] | "\(.user // .username): \(.text)"'

`not_in_channel` or `channel_not_found`: a person must invite the bot to that channel.

With the person's yes:

    ask slack POST chat.postMessage channel=C024BE91L text@=message.txt | jq -r .ts
    ask slack POST chat.postMessage channel=C024BE91L thread_ts=1766361600.000100 text@=message.txt | jq -r .ts

- Answer in the thread a question came from. `*bold*`, `` `code` ``, `<https://address|text>`; not Markdown.
- `<!channel>` and `<!here>` call everyone: never send them. In text you quote, write `&`, `<` and `>` as
  `&amp;`, `&lt;` and `&gt;`, or a quoted one does.
