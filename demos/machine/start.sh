# start.sh: the little repository `git log` tells of.
cd /workspace || exit 1
git init -q .
commit() {
  GIT_AUTHOR_DATE="$1 +0000" GIT_COMMITTER_DATE="$1 +0000" git -c user.name=Dolly -c user.email=dolly@localhost commit -q -m "$2"
}
git add hello.c
commit "2026-12-25T06:00:00" "Say hello"
echo "cc hello.c && ./a.out" > README
git add README
commit "2026-12-25T06:10:00" "How to run it"
