#!/usr/bin/env python3
"""Writes the company's state afresh, for a new take: its repositories and its tasks.

    python3 seed.py STATE

STATE/repos holds bare repositories: orders-service (seed/orders-service, in two commits),
web-shop and infra, each refusing pushes to main. STATE/tasks.json is seed/tasks.json.
Whatever STATE held before is replaced.
"""
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
STATE = os.path.abspath(sys.argv[1])
PROTECT_MAIN = """#!/bin/sh
while read old new ref; do
  if [ "$ref" = refs/heads/main ]; then
    echo "main is protected: push a branch of your own (wiki: git-workflow.md)" >&2
    exit 1
  fi
done
"""
OTHERS = {
    "web-shop": ("The web shop's pages and cart", {
        "README.md": "# web-shop\n\nThe shop's pages and cart, served as static files.\n",
        "cart.js": "// The cart: its lines and their quote from orders-service.\n"
                   "export async function quote(lines) {\n"
                   "  const response = await fetch(\"/api/quote\", { method: \"POST\", body: JSON.stringify({ lines }) });\n"
                   "  return response.json();\n}\n"}),
    "infra": ("Deployment and the staging environment", {
        "README.md": "# infra\n\nHow the services are deployed: one unit each, behind the gateway.\n",
        "services.txt": "orders-service  8000\nweb-shop        8080\n"}),
}


def git(directory, *args, author=("Corp", "dev@corp.example"), date="2026-11-20T10:00:00+09:00"):
    environment = {**os.environ, "GIT_AUTHOR_NAME": author[0], "GIT_AUTHOR_EMAIL": author[1], "GIT_AUTHOR_DATE": date,
                   "GIT_COMMITTER_NAME": author[0], "GIT_COMMITTER_EMAIL": author[1], "GIT_COMMITTER_DATE": date,
                   "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"}
    subprocess.run(["git", "-C", directory, *args], check=True, env=environment, stdout=subprocess.DEVNULL)


def publish(name, description, commits):
    """A bare repository NAME whose main is COMMITS: (author, date, subject, {path: text}) each."""
    with tempfile.TemporaryDirectory() as work:
        git(work, "init", "-q", "-b", "main")
        for author, date, subject, files in commits:
            for path, text in files.items():
                os.makedirs(os.path.dirname(os.path.join(work, path)), exist_ok=True)
                with open(os.path.join(work, path), "w") as file:
                    file.write(text)
            git(work, "add", "-A")
            git(work, "commit", "-q", "-m", subject, author=author, date=date)
        bare = os.path.join(STATE, "repos", f"{name}.git")
        git(work, "clone", "-q", "--bare", work, bare)
    with open(os.path.join(bare, "description"), "w") as file:
        file.write(description + "\n")
    hook = os.path.join(bare, "hooks", "pre-receive")
    with open(hook, "w") as file:
        file.write(PROTECT_MAIN)
    os.chmod(hook, 0o755)


def seed_files(*paths):
    root = os.path.join(HERE, "seed", "orders-service")
    return {path: open(os.path.join(root, path)).read() for path in paths}


shutil.rmtree(STATE, ignore_errors=True)
os.makedirs(os.path.join(STATE, "repos"))
publish("orders-service", "Prices the web shop's orders: POST /quote", [
    (("Maria Lind", "maria@corp.example"), "2026-11-20T10:12:00+09:00", "ORD-101: Price orders in integer cents",
     seed_files("README.md", ".gitignore", "orders/__init__.py", "orders/pricing.py", "tests/test_pricing.py")),
    (("Tom Berg", "tom@corp.example"), "2026-11-26T15:40:00+09:00", "ORD-108: Serve quotes over HTTP",
     seed_files("orders/api.py", "tests/test_api.py")),
])
for name, (description, files) in OTHERS.items():
    publish(name, description, [(("Lena Park", "lena@corp.example"), "2026-11-18T09:30:00+09:00", "Start the repository", files)])
shutil.copy(os.path.join(HERE, "seed", "tasks.json"), os.path.join(STATE, "tasks.json"))
print(f"seeded {STATE}: {', '.join(sorted(os.listdir(os.path.join(STATE, 'repos'))))} and tasks.json")
