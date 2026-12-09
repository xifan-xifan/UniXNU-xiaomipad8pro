#define _DARWIN_C_SOURCE 1
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/param.h>
#include <sys/mount.h>
#include <sys/attr.h>
#ifndef O_EVTONONLY
#define O_EVTONONLY 0x00200000
#endif
extern int openbyid_np(const char *, uint64_t *);

static void info(const char *p)
{
	struct stat st;
	unsigned long long uid = 0;
	struct { struct attrlist al; unsigned long long v; } bu;
	if (lstat(p, &st) != 0) { printf("%-46s lstat=FAIL %d\n", p, errno); return; }
	memset(&bu, 0, sizeof(bu));
	bu.al.bitmapcount = ATTR_BIT_MAP_COUNT;
	bu.al.commonattr = ATTR_CMN_FILEID;
	if (getattrlist(p, &bu.al, &bu.v, sizeof(bu), FSOPT_NOFOLLOW) == 0) uid = bu.v;
	printf("%-46s mode=%o nlink=%u size=%lld dev=%u fileid=%llu\n",
	    p, st.st_mode, st.st_nlink, (long long)st.st_size, (unsigned)st.st_dev, uid);
}

static void tryopen(const char *p, int flags, const char *tag)
{
	int fd = open(p, flags);
	printf("   open %-12s -> %s", tag, fd >= 0 ? "OK" : strerror(errno));
	if (fd >= 0) { char b; ssize_t n = read(fd, &b, 1); printf(", read1=%zd", n); close(fd); }
	printf("\n");
}

int main(int argc, char **argv)
{
	for (int i = 1; i < argc; i++) {
		char *p = argv[i];
		struct stat st;
		unsigned long long u = 0;
		struct { struct attrlist al; unsigned long long v; } bu;
		info(p);
		tryopen(p, O_RDONLY, "RDONLY");
		tryopen(p, O_SYMLINK | O_NOFOLLOW, "SYMLINK");
		tryopen(p, O_EVTONONLY, "EVTONONLY");
		memset(&bu, 0, sizeof(bu));
		bu.al.bitmapcount = ATTR_BIT_MAP_COUNT;
		bu.al.commonattr = ATTR_CMN_FILEID;
		if (getattrlist(p, &bu.al, &bu.v, sizeof(bu), FSOPT_NOFOLLOW) == 0) u = bu.v;
		int fd = openbyid_np(p, &u);
		printf("   openbyid_np id=%llu -> %s", u, fd >= 0 ? "OK" : strerror(errno));
		if (fd >= 0) { char b; printf(", read1=%zd", read(fd, &b, 1)); close(fd); }
		printf("\n");
		(void)st;
	}
	return 0;
}