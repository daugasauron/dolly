/* No load average is kept: musl's would report sysinfo's zeros as one. */
#include <stdlib.h>

int getloadavg(double *averages, int count)
{
	return -1;
}
