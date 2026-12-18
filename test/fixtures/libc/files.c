/* Reads, writes, offsets, metadata and sizes of a regular file. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/uio.h>
#include <unistd.h>
#include "check.h"

int main(void)
{
	char directory[] = "/tmp/files-XXXXXX";
	CHECK(mkdtemp(directory) != NULL);
	CHECK(chdir(directory) == 0);

	int file = open("data", O_RDWR | O_CREAT | O_EXCL, 0644);
	CHECK(file >= 3);
	CHECK(open("data", O_RDWR | O_CREAT | O_EXCL, 0644) == -1 && errno == EEXIST);
	CHECK(write(file, "hello, world", 12) == 12);
	CHECK(lseek(file, 0, SEEK_CUR) == 12);
	CHECK(lseek(file, 7, SEEK_SET) == 7);
	char buffer[64] = {0};
	CHECK(read(file, buffer, sizeof(buffer)) == 5 && !memcmp(buffer, "world", 5));
	CHECK(read(file, buffer, sizeof(buffer)) == 0);
	CHECK(pread(file, buffer, 5, 0) == 5 && !memcmp(buffer, "hello", 5));
	CHECK(pwrite(file, "HELLO", 5, 0) == 5);
	CHECK(lseek(file, 0, SEEK_CUR) == 12);
	struct iovec parts[2] = {{"ab", 2}, {"cde", 3}};
	CHECK(lseek(file, 0, SEEK_END) == 12 && writev(file, parts, 2) == 5);
	char first[3] = {0}, second[20] = {0};
	struct iovec into[2] = {{first, 2}, {second, sizeof(second)}};
	CHECK(lseek(file, 0, SEEK_SET) == 0 && readv(file, into, 2) == 17);
	CHECK(!memcmp(first, "HE", 2) && !memcmp(second, "LLO, worldabcde", 15));

	struct stat status;
	CHECK(fstat(file, &status) == 0 && S_ISREG(status.st_mode) && status.st_size == 17 && status.st_nlink == 1);
	CHECK(stat("data", &status) == 0 && status.st_size == 17);
	CHECK(ftruncate(file, 4) == 0 && fstat(file, &status) == 0 && status.st_size == 4);
	CHECK(truncate("data", 100) == 0 && stat("data", &status) == 0 && status.st_size == 100);
	CHECK(fsync(file) == 0 && fdatasync(file) == 0);
	CHECK(posix_fadvise(file, 0, 0, POSIX_FADV_SEQUENTIAL) == 0);
	CHECK(posix_fadvise(99, 0, 0, POSIX_FADV_SEQUENTIAL) == EBADF);

	const struct timespec times[2] = {{1000, 5}, {2000, 7}};
	CHECK(utimensat(AT_FDCWD, "data", times, 0) == 0 && stat("data", &status) == 0);
	CHECK(status.st_atim.tv_sec == 1000 && status.st_mtim.tv_sec == 2000 && status.st_mtim.tv_nsec == 7);
	CHECK(futimens(file, NULL) == 0 && fstat(file, &status) == 0 && status.st_mtim.tv_sec > 2000);

	struct statvfs volume;
	CHECK(statvfs("/", &volume) == 0 && volume.f_bsize > 0);
	CHECK(fstatvfs(file, &volume) == 0);

	CHECK(close(file) == 0);
	CHECK(close(file) == -1 && errno == EBADF);
	CHECK(read(file, buffer, 1) == -1 && errno == EBADF);
	CHECK(open("missing", O_RDONLY) == -1 && errno == ENOENT);
	CHECK(open("data", O_RDONLY | O_DIRECTORY) == -1 && errno == ENOTDIR);
	CHECK(stat("data/x", &status) == -1 && errno == ENOTDIR);
	CHECK(open("data", O_WRONLY | O_APPEND) >= 0);
	/* O_TRUNC marks the modification time; a descriptor only for reading truncates nothing. */
	const struct timespec old[2] = {{1000, 0}, {1000, 0}};
	CHECK(utimensat(AT_FDCWD, "data", old, 0) == 0);
	const int emptied = open("data", O_WRONLY | O_TRUNC), reading = open("data", O_RDONLY);
	CHECK(emptied >= 0 && fstat(emptied, &status) == 0 && status.st_size == 0 && status.st_mtim.tv_sec > 1000);
	CHECK(reading >= 0 && ftruncate(reading, 10) == -1 && errno == EINVAL);
	CHECK(unlink("data") == 0 && chdir("/") == 0 && rmdir(directory) == 0);
	return failures != 0;
}
