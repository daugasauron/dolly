// The engineering example's conversation, the model's side of it scripted: a ticket is chosen, read, done on a
// branch with a test, shown, and on the person's yes pushed, its pull request opened and the ticket moved.
// company-browser.mjs plays it as a test; what the commands print is the stand-ins', Git's and Python's own.
const repository = "/workspace/orders-service", bash = (command, timeout = 120) => ["bash", { command, timeout }];
export const edits = {
  "orders/api.py": [
    { oldText: `def respond(start_response, status, body):
    data = json.dumps(body).encode()
    start_response(status, [("Content-Type", "application/json"), ("Content-Length", str(len(data)))])`,
    newText: `def respond(start_response, status, body, headers=()):
    data = json.dumps(body).encode()
    start_response(status, [("Content-Type", "application/json"), ("Content-Length", str(len(data))), *headers])` },
    { oldText: `    if (method, path) != ("POST", "/quote"):
        return respond(start_response, "404 Not Found", {"error": "not found"})
`, newText: `    if path != "/quote":
        return respond(start_response, "404 Not Found", {"error": "not found"})
    if method != "POST":
        return respond(start_response, "405 Method Not Allowed", {"error": "use POST"}, [("Allow", "POST")])
` }],
  "tests/test_api.py": [
    { oldText: `    def test_pricing_errors_are_bad_requests(self):`, newText: `    def test_quote_answers_other_methods_with_405_and_allow(self):
        answer = {}
        environ = {"REQUEST_METHOD": "GET", "PATH_INFO": "/quote", "wsgi.input": io.BytesIO()}
        application(environ, lambda status, headers: answer.update(status=status, headers=dict(headers)))
        self.assertEqual((answer["status"], answer["headers"].get("Allow")), ("405 Method Not Allowed", "POST"))

    def test_unknown_path_is_not_found(self):
        self.assertEqual(call("GET", "/elsewhere")[0], "404 Not Found")

    def test_pricing_errors_are_bad_requests(self):` }],
};
export const branch = "fix/ord-140-quote-method", subject = "ORD-140: Answer 405 for other methods on /quote";
const body = "GET /quote answered 404, as if there were no such path. It is now a 405 with Allow: POST. An unknown path is still a 404.\n\n" +
  "Tests: two new ones; the whole suite passes.";

export const story = [
  { says: "Which ORD tickets are open", answer: "Two are open:\n\n- **ORD-142**, high: discount codes in quotes. It waits for a decision on free shipping.\n" +
      "- **ORD-140**, low: answer 405 for GET /quote. It is small and nothing is in its way.\n\nI would start with ORD-140.", calls: [
    bash(`ask jira search/jql jql='project = ORD AND status = "To Do" ORDER BY updated DESC' fields=summary,status,priority | jq -r '.issues[] | "\\(.key) \\(.fields.priority.name): \\(.fields.summary)"'`),
    bash(`ask jira issue/ORD-142 fields=description | jq -r .fields.description | tail -n 1`)] },
  { says: "Do ORD-140", answer: "Done on the branch `" + branch + "`, not pushed yet. In `orders/api.py`:\n\n```diff\n" +
      `-    if (method, path) != ("POST", "/quote"):
+    if path != "/quote":
         return respond(start_response, "404 Not Found", {"error": "not found"})
+    if method != "POST":
+        return respond(start_response, "405 Method Not Allowed", {"error": "use POST"}, [("Allow", "POST")])
` + "```\n\n`respond` takes the extra header. Two new tests; all 13 pass.\n\nShall I push it, open the pull request and move the ticket to In Review?", calls: [
    bash(`ask jira issue/ORD-140 | jq -r '.fields | .summary, .description'`),
    bash(`ask confluence rest/api/search cql='type = page AND text ~ "branch"' | jq -r '.results[] | "\\(.content.id) \\(.title)"'; ask confluence api/v2/pages/4001 body-format=storage | jq -r .body.storage.value`),
    bash(`cd /workspace && git clone company:acme/orders-service.git 2>&1 && cd orders-service && git checkout -b ${branch} 2>&1 && cat orders/api.py`),
    ...Object.entries(edits).map(([path, changes]) => ["edit", { path: `${repository}/${path}`, edits: changes }]),
    bash(`cd ${repository} && python3 -m unittest discover -s tests 2>&1 | tail -n 4; git diff --stat`, 300)] },
  { says: "Yes, push it", answer: "Pull request 1 is open for review, and ORD-140 is In Review with a comment that names the branch.", calls: [
    bash(`cd ${repository} && git commit -qam '${subject}' && git push origin ${branch} 2>&1; echo "push $?"`),
    ["write", { path: "/tmp/pull.md", content: body }],
    bash(`ask github POST repos/acme/orders-service/pulls title='${subject}' head=${branch} base=main body@=/tmp/pull.md | jq -r .html_url`),
    bash(`printf %s 'Pushed ${branch}, pull request 1. The whole suite passes.' > /tmp/comment.txt; ask jira POST issue/ORD-140/comment body@=/tmp/comment.txt | jq -r .body
ask jira issue/ORD-140/transitions | jq -r '.transitions[] | "\\(.id) \\(.name)"'; ask jira POST issue/ORD-140/transitions transition:='{"id": "13"}'; echo "moved $?"; ask jira issue/ORD-140 | jq -r .fields.status.name`)] },
];
