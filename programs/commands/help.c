#include <stdio.h>
#include <string.h>

int main(int argc, char **argv) {
  if (argc > 2 || (argc == 2 && strcmp(argv[1], "--help") != 0)) {
    fputs("usage: help\n", stderr);
    return 2;
  }
  fputs("Slop is Dolly's shell: POSIX-like, not Bash\n", stdout);
  fputs("commands are files on PATH (echo $PATH): ls /bin /usr/bin lists them;\n", stdout);
  fputs("  man NAME prints a command's page and NAME --help its usage\n", stdout);
  fputs("  (man -k WORD lists the pages that name WORD)\n", stdout);
  fputs("the platform is described in /usr/share/doc/dolly/docs: slop.md is the shell\n", stdout);
  fputs("  language, process-model.md processes and their limits;\n", stdout);
  fputs("  amy install dolly-docs brings the directory to an image without it\n", stdout);
  fputs("not supported: job control (jobs, fg, bg, kill %N), aliases, ulimit, arrays,\n", stdout);
  fputs("  [[ ]], declare, let, brace expansion {a,b}, ${VAR/a/b}, ${VAR:1:2}, ((...)),\n", stdout);
  fputs("  <<<, <(...), printf -v; a glob that matches nothing stays as typed\n", stdout);
  fputs("functions nest 63 deep; trap takes EXIT HUP INT QUIT USR1 USR2 PIPE TERM\n", stdout);
  fputs("pipelines: programs run at the same time, so seq 1 999999999 | head -n1 ends\n", stdout);
  fputs("  at once; a builtin, function or compound stage finishes before the next\n", stdout);
  fputs("  stage reads its output\n", stdout);
  fputs("background: PROGRAM & and a | b & start programs; $! is the last PID;\n", stdout);
  fputs("  wait [PID...] collects them; wrap anything else as slop -c '...' &\n", stdout);
  fputs("one user and no permission bits: the modes ls -l prints are fixed and nothing\n", stdout);
  fputs("  checks them; chmod, umask, install -m and mkdir -m change nothing, and\n", stdout);
  fputs("  there is no chown, id, whoami or df\n", stdout);
  fputs("processes: cat /proc/processes lists them, as ps does (in default;\n", stdout);
  fputs("  elsewhere amy install ps)\n", stdout);
  fputs("limits: 1024 descriptors and 16 GiB of memory per process, 56 processes,\n", stdout);
  fputs("  384 threads in all, 64 KiB pipes; getrlimit reports them\n", stdout);
  fputs("a program that exits 126 was refused or failed: its stderr says why\n", stdout);
  return 0;
}
