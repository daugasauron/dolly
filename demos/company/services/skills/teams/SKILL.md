---
name: teams
description: Post a message to the company's Microsoft Teams channel. It cannot read Teams. Use it to tell the channel about finished work.
---
Read the services skill first. There is one channel, chosen by who set this up, and no way to read, change
or delete a message.

With the person's yes, the text of `message.txt`:

    ask teams POST '' type=message attachments:="$(jq -n --rawfile text message.txt '[{contentType: "application/vnd.microsoft.card.adaptive", content: {type: "AdaptiveCard", version: "1.4", body: [{type: "TextBlock", wrap: true, text: $text}]}}]')"

An answer with status 0 means Teams took it, not that it is shown: ask the person to look.
