/* Directories, names, links and the working directory. */
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include "check.h"

static int entries(const char *path)
{
	DIR *directory = opendir(path);
	if (!directory) return -1;
	int count = 0;
	for (struct dirent *entry; (entry = readdir(directory));)
		if (strcmp(entry->d_name, ".") && strcmp(entry->d_name, "..")) ++count;
	closedir(directory);
	return count;
}

int main(void)
{
	char directory[] = "/tmp/directories-XXXXXX", path[PATH_MAX];
	CHECK(mkdtemp(directory) != NULL);
	CHECK(chdir(directory) == 0);
	CHECK(getcwd(path, sizeof(path)) && !strcmp(path, directory));
	CHECK(getcwd(path, 3) == NULL && errno == ERANGE);

	CHECK(mkdir("sub", 0755) == 0);
	CHECK(mkdir("sub", 0755) == -1 && errno == EEXIST);
	int file = open("sub/a", O_WRONLY | O_CREAT, 0644);
	CHECK(file >= 0 && write(file, "x", 1) == 1 && close(file) == 0);
	CHECK(rename("sub/a", "sub/b") == 0 && access("sub/a", F_OK) == -1 && errno == ENOENT);
	CHECK(access("sub/b", R_OK | W_OK) == 0);
	/* No hard links: EPERM, as Linux says for a file system without them. */
	CHECK(link("sub/b", "sub/c") == -1 && errno == EPERM);
	struct stat status;
	CHECK(stat("sub/b", &status) == 0 && status.st_nlink == 1);
	CHECK(symlink("b", "sub/d") == 0);
	CHECK(lstat("sub/d", &status) == 0 && S_ISLNK(status.st_mode));
	CHECK(stat("sub/d", &status) == 0 && S_ISREG(status.st_mode));
	char target[16] = {0};
	CHECK(readlink("sub/d", target, sizeof(target)) == 1 && target[0] == 'b');
	CHECK(entries("sub") == 2);
	CHECK(chmod("sub/b", 0600) == 0 && chown("sub/b", 0, 0) == 0);
	CHECK(chmod("sub/missing", 0600) == -1 && errno == ENOENT);
	/* Names as Linux resolves them: no dot renamed, a slash after a file, a link and a slash
	 * removing no directory, and a file made where a dangling link points. */
	CHECK(rename("sub/.", "other") == -1 && errno == EINVAL);
	CHECK(rename("sub", "sub/inside") == -1 && errno == EINVAL);
	CHECK(stat("sub/b/", &status) == -1 && errno == ENOTDIR);
	CHECK(symlink("sub", "link") == 0 && stat("link/", &status) == 0 && S_ISDIR(status.st_mode));
	CHECK(rmdir("link/") == -1 && errno == ENOTDIR && unlink("link") == 0);
	CHECK(symlink("made", "sub/dangling") == 0);
	file = open("sub/dangling", O_WRONLY | O_CREAT, 0644);
	CHECK(file >= 0 && close(file) == 0 && access("sub/made", F_OK) == 0);
	CHECK(open("sub/dangling", O_WRONLY | O_CREAT | O_EXCL, 0644) == -1 && errno == EEXIST);
	CHECK(unlink("sub/dangling") == 0 && unlink("sub/made") == 0);

	int handle = open("sub", O_RDONLY | O_DIRECTORY);
	CHECK(handle >= 0);
	CHECK(fstatat(handle, "b", &status, 0) == 0 && status.st_size == 1);
	CHECK(fstatat(handle, "d", &status, AT_SYMLINK_NOFOLLOW) == 0 && S_ISLNK(status.st_mode));
	CHECK(faccessat(handle, "b", F_OK, 0) == 0);
	CHECK(mkdirat(handle, "deeper", 0755) == 0 && unlinkat(handle, "deeper", AT_REMOVEDIR) == 0);
	CHECK(fchdir(handle) == 0 && getcwd(path, sizeof(path)) && !strcmp(strrchr(path, '/'), "/sub"));
	CHECK(close(handle) == 0 && chdir("..") == 0);

	CHECK(rmdir("sub") == -1 && errno == ENOTEMPTY);
	CHECK(unlink("sub/b") == 0 && unlink("sub/d") == 0);
	CHECK(unlink("sub") == -1);
	CHECK(rmdir("sub") == 0 && entries(".") == 0);
	CHECK(chdir("/") == 0 && rmdir(directory) == 0);
	CHECK(chdir(directory) == -1 && errno == ENOENT);
	return failures != 0;
}
