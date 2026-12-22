# A Confluence page as plain text: sh page.sh ID
curl -sS --fail-with-body "http://127.0.0.1:9120/confluence/wiki/api/v2/pages/$1?body-format=storage" > /tmp/page.json || { cat /tmp/page.json; exit 1; }
python3 - <<'END'
import html, json, re
page = json.load(open("/tmp/page.json"))
text = page["body"]["storage"]["value"]
text = re.sub(r"<li[^>]*>", "\n- ", text)
text = re.sub(r"<h(\d)[^>]*>", lambda found: "\n\n" + "#" * int(found[1]) + " ", text)
text = re.sub(r"<(p|tr|br|pre|table)\b[^>]*>|</h\d>", "\n", text)
text = re.sub(r"</t[dh]>", " | ", text)
text = re.sub(r"<!\[CDATA\[(.*?)\]\]>", lambda found: html.escape(found[1]), text, flags=re.S)
print("# " + page["title"] + "\n" + html.unescape(re.sub(r"<[^>]+>", "", text)))
END
