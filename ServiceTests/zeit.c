// Stellt die Uhr für einen Prozess. Nur die Wanduhr, Wartezeiten laufen normal weiter.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdlib.h>
#include <sys/time.h>
#include <time.h>
static long long off = 0; static int seen = 0;
static void init(void) { if (!seen) { seen = 1; const char *e = getenv("ZEIT"); if (e) off = atoll(e); } }
void zeit_set(long long s) { init(); off = s; }
long long zeit_get(void) { init(); return off; }
int clock_gettime(clockid_t id, struct timespec *t) {
  static int (*real)(clockid_t, struct timespec *) = 0; if (!real) real = dlsym(RTLD_NEXT, "clock_gettime");
  init(); int r = real(id, t); if (id == CLOCK_REALTIME || id == CLOCK_REALTIME_COARSE) t->tv_sec += off; return r; }
int gettimeofday(struct timeval *restrict t, void *restrict z) { struct timespec s; clock_gettime(CLOCK_REALTIME, &s); t->tv_sec = s.tv_sec; t->tv_usec = s.tv_nsec / 1000; return 0; }
time_t time(time_t *p) { struct timespec s; clock_gettime(CLOCK_REALTIME, &s); if (p) *p = s.tv_sec; return s.tv_sec; }
