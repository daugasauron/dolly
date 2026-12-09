"""Upstream Popen with Dolly spawn; pipes, waits and signals use Dolly libc."""

import errno
import os
import subprocess as _subprocess

import _dolly_process

# subprocess deliberately skipped importing native fork_exec on this target.
# Its destructor-safe references still need the actual in-Wasm POSIX functions.
for _name in ("waitpid", "waitstatus_to_exitcode", "WIFSTOPPED", "WSTOPSIG", "WNOHANG"):
    setattr(_subprocess._del_safe, _name, getattr(os, _name))


class Popen(_subprocess.Popen):
    def _get_handles(self, stdin, stdout, stderr):
        if self.pipesize > 0:
            raise NotImplementedError("Dolly pipes have a fixed capacity")
        return super()._get_handles(stdin, stdout, stderr)

    def _execute_child(self, args, executable, preexec_fn, close_fds,
                       pass_fds, cwd, env, startupinfo, creationflags, shell,
                       p2cread, p2cwrite, c2pread, c2pwrite, errread, errwrite,
                       restore_signals, gid, gids, uid, umask,
                       start_new_session, process_group):
        # Each Dolly process leads its own session and group already, as
        # start_new_session and process_group=0 ask (meson test asks for them).
        if preexec_fn is not None or \
                startupinfo is not None or creationflags or \
                gid is not None or gids is not None or uid is not None or \
                umask != -1 or process_group not in (-1, 0):
            raise NotImplementedError(
                "Dolly spawn does not support preexec functions, identities or another process group"
            )
        mappings = {}
        for descriptor in set(pass_fds):
            if not isinstance(descriptor, int) or not 0 <= descriptor <= 0x7fffffff:
                raise ValueError("bad value(s) in pass_fds")
            os.get_inheritable(descriptor)
            mappings[descriptor] = descriptor
        for target, source in enumerate((p2cread, c2pwrite, errwrite)):
            if source != -1:
                mappings[target] = source
        arguments = ([os.fsdecode(args)] if isinstance(args, (str, bytes, os.PathLike))
                     else [os.fsdecode(value) for value in args])
        if not arguments:
            raise ValueError("process argument list is empty")
        if shell:
            arguments = [os.fsdecode(executable) if executable is not None else "/bin/slop",
                         "-c", *arguments]
        program = os.fsdecode(executable) if executable is not None else arguments[0]
        directory = os.getcwd() if cwd is None else os.path.abspath(os.fsdecode(cwd))
        environment = {os.fsdecode(key): os.fsdecode(value)
                       for key, value in (os.environ if env is None else env).items()}
        if any("=" in key or "\0" in key or "\0" in value for key, value in environment.items()):
            raise ValueError("invalid environment entry")
        if "/" not in program:
            # Executability is the Wasm ABI, not permission bits.
            for entry in environment.get("PATH", os.defpath).split(os.pathsep):
                candidate = os.path.join(directory, entry, program)
                if os.path.isfile(candidate):
                    program = candidate
                    break
            else:
                raise FileNotFoundError(errno.ENOENT, os.strerror(errno.ENOENT), program)
        else:
            program = os.path.join(directory, program)
        self.pid = _dolly_process.spawn(
            program, arguments, [f"{key}={value}" for key, value in environment.items()],
            directory, close_fds, tuple((source, target) for target, source in mappings.items()),
        )
        self._child_created = True
        self._close_pipe_fds(p2cread, p2cwrite, c2pread, c2pwrite, errread, errwrite)
