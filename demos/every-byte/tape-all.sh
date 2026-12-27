# tape-all.sh [PLAIN NAME...]: every program of this image tapes its calls from now on, but for the demo itself and its window
# manager. The programs NAMEd stay as they were in the folder PLAIN.
if test $# -gt 0; then
  plain=$1; shift; mkdir -p "$plain"
  for name; do cp "$(command -v "$name")" "$plain/$name"; done
fi
for file in /bin/* /usr/bin/* /usr/libexec/dolly/process-bin/* /usr/libexec/git-core/*; do
  case $file in */every-byte|*/solo|*/taped) continue;; esac
  if test -f "$file" && test ! -L "$file"; then echo "$file"; fi
done > /tmp/programs
taped /usr/lib/every-byte/tape.wasm $(cat /tmp/programs)
rm /tmp/programs
