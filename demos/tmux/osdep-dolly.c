/* tmux's operating system file for Dolly, beside upstream's osdep-*.c. */
#include <sys/types.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <sys/stat.h>

#include <dolly/runtime.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <pty.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "tmux.h"

/*
 * The process in the foreground of the pane on master `fd`, as
 * /proc/processes lists them: the newest child of the program the pane
 * started, the command its shell runs, or that program itself. Dolly has no
 * process groups for tcgetpgrp to name. Its arguments go to `command`.
 */
static pid_t
osdep_foreground(int fd, char **command)
{
	struct window_pane	*wp;
	FILE			*list;
	char			 line[2048];
	long			 pid, parent;
	pid_t			 pane = -1, found = -1;
	int			 offset;

	RB_FOREACH(wp, window_pane_tree, &all_window_panes) {
		if (wp->fd == fd)
			pane = wp->pid;
	}
	if (pane == -1 || (list = fopen("/proc/processes", "r")) == NULL)
		return (-1);
	while (fgets(line, sizeof line, list) != NULL) {
		offset = 0;
		if (sscanf(line, "%ld %ld %*s %n", &pid, &parent, &offset) < 2 ||
		    (pid != pane && parent != pane))
			continue;
		found = pid;
		if (command != NULL) {
			free(*command);
			line[strcspn(line, "\n")] = '\0';
			*command = xstrdup(line + offset);
		}
	}
	fclose(list);
	return (found);
}

char *
osdep_get_name(int fd, __unused char *tty)
{
	char	*command = NULL;

	osdep_foreground(fd, &command);
	return (command);
}

char *
osdep_get_cwd(int fd)
{
	static char	 target[PATH_MAX];
	char		 path[64];
	ssize_t		 n;
	pid_t		 pid;

	if ((pid = osdep_foreground(fd, NULL)) == -1)
		return (NULL);
	snprintf(path, sizeof path, "/proc/%ld/cwd", (long)pid);
	if ((n = readlink(path, target, sizeof target - 1)) <= 0)
		return (NULL);
	target[n] = '\0';
	return (target);
}

struct event_base *
osdep_event_init(void)
{
	return (event_init());
}

/* The file execvp would run: the name itself, or its first match on PATH. */
static char *
osdep_find_program(const char *name, struct environ *env)
{
	struct environ_entry	*envent = environ_find(env, "PATH");
	const char		*path, *end;
	char			*candidate;

	if (strchr(name, '/') != NULL)
		return (xstrdup(name));
	path = (envent != NULL && envent->value != NULL) ? envent->value :
	    _PATH_DEFPATH;
	for (; *path != '\0'; path = *end == ':' ? end + 1 : end) {
		end = path + strcspn(path, ":");
		xasprintf(&candidate, "%.*s/%s", (int)(end - path), path, name);
		if (access(candidate, X_OK) == 0)
			return (candidate);
		free(candidate);
	}
	return (xstrdup(name));
}

/*
 * The program and arguments execl or execvp would run: `cmd` by the shell, a
 * login shell when there is nothing to run, else argv.
 */
static char **
osdep_command(struct environ *env, const char *shell, const char *cmd,
    int argc, char **argv, char **program, int *count)
{
	const char	 *slash = strrchr(shell, '/');
	const char	 *base = (slash != NULL && slash[1] != '\0') ?
			      slash + 1 : shell;
	char		**args;

	if (cmd == NULL && argc != 0) {
		*program = osdep_find_program(argv[0], env);
		*count = argc;
		return (cmd_copy_argv(argc, argv));
	}
	args = xcalloc(4, sizeof *args);
	xasprintf(&args[0], "%s%s", cmd == NULL ? "-" : "", base);
	if (cmd != NULL) {
		args[1] = xstrdup("-c");
		args[2] = xstrdup(cmd);
	}
	*program = xstrdup(shell);
	*count = cmd == NULL ? 1 : 3;
	return (args);
}

/*
 * Dolly has spawn, not fork: this is fork and what tmux does in the child
 * before it execs. The program starts on the three descriptors with the
 * environment and no other descriptor of the server, in `cwd` or, when that
 * is NULL, the server's directory. Returns its pid, or -1.
 */
static pid_t
osdep_run(struct environ *env, const char *cwd, const char *shell,
    const char *cmd, int argc, char **argv, int in, int out, int err)
{
	struct environ_entry	 *envent;
	char			**envp = NULL, **args, *program;
	size_t			  envc = 0;
	int			  pid, count, i;

	for (envent = environ_first(env); envent != NULL;
	    envent = environ_next(envent)) {
		if (envent->value == NULL || *envent->name == '\0' ||
		    (envent->flags & ENVIRON_HIDDEN))
			continue;
		envp = xreallocarray(envp, envc + 2, sizeof *envp);
		xasprintf(&envp[envc++], "%s=%s", envent->name, envent->value);
	}
	if (envp == NULL)
		envp = xcalloc(1, sizeof *envp);
	envp[envc] = NULL;

	args = osdep_command(env, shell, cmd, argc, argv, &program, &count);
	pid = dolly_spawn_env_cwd(program, count, args, envp, cwd, in, out,
	    err, -1);

	for (i = 0; i < count; i++)
		free(args[i]);
	free(args);
	while (envc != 0)
		free(envp[--envc]);
	free(envp);
	free(program);
	if (pid < 0) {
		errno = -pid;
		return (-1);
	}
	return (pid);
}

/* forkpty for a pane, in the directory spawn.c has changed to. */
pid_t
osdep_spawn(int *master, char *tty, struct winsize *ws, struct environ *env,
    const char *shell, int argc, char **argv)
{
	int	slave, error;
	pid_t	pid;

	if (openpty(master, &slave, tty, NULL, ws) != 0)
		return (-1);
	pid = osdep_run(env, NULL, shell, argc == 1 ? argv[0] : NULL,
	    argc == 1 ? 0 : argc, argv, slave, slave, slave);
	error = errno;
	close(slave);
	if (pid == -1)
		close(*master);
	errno = error;
	return (pid);
}

/*
 * fork or forkpty for a job, as job.c's child sets it up: in `cwd`, the home
 * directory or the root, on a new pseudo-terminal or on `out` with errors
 * there too or discarded.
 */
pid_t
osdep_job(int flags, int *master, char *tty, struct winsize *ws, int out,
    struct environ *env, const char *cwd, const char *shell, const char *cmd,
    int argc, char **argv)
{
	const char	*home = find_home(), *directory = NULL;
	int		 err = out, opened = -1, error;
	pid_t		 pid;

	if (cwd != NULL) {
		if (*cwd == '/' && access(cwd, X_OK) == 0)
			directory = cwd;
		else if (home != NULL && *home == '/' && access(home, X_OK) == 0)
			directory = home;
		else
			directory = "/";
		environ_set(env, "PWD", 0, "%s", directory);
	}
	if (cmd != NULL && (flags & JOB_DEFAULTSHELL))
		environ_set(env, "SHELL", 0, "%s", shell);

	if (flags & JOB_PTY) {
		if (openpty(master, &opened, tty, NULL, ws) != 0)
			return (-1);
		out = err = opened;
	} else if (~flags & JOB_SHOWSTDERR) {
		if ((opened = open(_PATH_DEVNULL, O_RDWR)) == -1)
			return (-1);
		err = opened;
	}
	pid = osdep_run(env, directory, shell, cmd, cmd != NULL ? 0 : argc,
	    argv, out, out, err);
	error = errno;
	if (opened != -1)
		close(opened);
	if (pid == -1 && (flags & JOB_PTY))
		close(*master);
	errno = error;
	return (pid);
}

/*
 * fork and daemon for the server, as proc_fork_and_daemon: the client starts
 * this program again as `tmux -D`, with the socket and configuration it was
 * given, on one end of a pair, and keeps the other. Returns the client's end.
 * Dolly's sockets pass no descriptor and a slave has no name, so the server
 * stands on the client's terminal, the one it opens as /dev/tty.
 */
int
osdep_start_server(void)
{
	char	 path[PATH_MAX], **args;
	int	 pair[2], null, argc = 0, level = log_get_level(), pid;
	ssize_t	 size;
	u_int	 i;

	if ((size = readlink("/proc/self/exe", path, sizeof path - 1)) == -1)
		fatal("readlink failed");
	path[size] = '\0';
	if (socketpair(AF_UNIX, SOCK_STREAM, PF_UNSPEC, pair) != 0)
		fatal("socketpair failed");
	if ((null = open(_PATH_DEVNULL, O_WRONLY)) == -1)
		fatal("open failed");
	args = xcalloc(4 + 2 * cfg_nfiles + level, sizeof *args);
	args[argc++] = path;
	args[argc++] = (char *)"-D";
	args[argc++] = (char *)"-S";
	args[argc++] = (char *)socket_path;
	for (i = 0; !cfg_quiet && i < cfg_nfiles; i++) {
		args[argc++] = (char *)"-f";
		args[argc++] = cfg_files[i];
	}
	while (level-- > 0)
		args[argc++] = (char *)"-v";
	pid = dolly_spawn(path, argc, args, pair[1],
	    isatty(STDIN_FILENO) ? STDIN_FILENO : null, null);
	free(args);
	close(null);
	close(pair[1]);
	if (pid < 0) {
		errno = -pid;
		fatal("spawn failed");
	}
	return (pair[0]);
}

/* The client a server serves from the start: its standard input, if a socket. */
int
osdep_client_fd(void)
{
	struct stat	sb;

	if (fstat(STDIN_FILENO, &sb) != 0 || !S_ISSOCK(sb.st_mode))
		return (-1);
	return (STDIN_FILENO);
}
