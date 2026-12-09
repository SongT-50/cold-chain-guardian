/* probe.c - measures OUR gate's decision round-trip as seen by a client:
 * time from write("PROPOSE ...") to the gate's reply (accept or reject).
 * Only our own software is measured (QNX Everywhere license 4.6(i)).
 * Also reports wake-up lateness: how much later than its 2 ms timer the client actually
 * ran. A starved client shows up there, not in the round-trip.
 * Usage (as root): probe <count> <deadline_us> <client_prio> <uid_after>  */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <fcntl.h>
#include <sched.h>
#include <pthread.h>
static double us(struct timespec a, struct timespec b) { return (b.tv_sec - a.tv_sec) * 1e6 + (b.tv_nsec - a.tv_nsec) / 1e3; }
static int cmp(const void *a, const void *b) { double x = *(double*)a, y = *(double*)b; return (x > y) - (x < y); }
int main(int argc, char **argv) {
    int n = argc > 1 ? atoi(argv[1]) : 1000; double dl = argc > 2 ? atof(argv[2]) : 1000;
    int prio = argc > 3 ? atoi(argv[3]) : 30; int uid = argc > 4 ? atoi(argv[4]) : 3000;
    struct sched_param sp = { .sched_priority = prio };
    pthread_setschedparam(pthread_self(), SCHED_FIFO, &sp);
    if (setgid(uid) != 0 || setuid(uid) != 0) { perror("setuid"); return 1; }
    int fd = open("/dev/coldchain/actuator", O_WRONLY); if (fd < 0) { perror("open"); return 1; }
    double *v = malloc(sizeof(double) * n); int miss = 0; double late_max = 0; int late_miss = 0;
    struct timespec t0, t1; clock_gettime(CLOCK_MONOTONIC, &t0);
    const char *m = "PROPOSE probe FAN 0\n"; size_t ml = strlen(m);
    for (int i = 0; i < n; i++) {
        struct timespec a, b; clock_gettime(CLOCK_MONOTONIC, &a);
        if (write(fd, m, ml) < 0) {}       /* accept or reject both count as a decision */
        clock_gettime(CLOCK_MONOTONIC, &b);
        v[i] = us(a, b); if (v[i] > dl) miss++;
        struct timespec s0, s1; clock_gettime(CLOCK_MONOTONIC, &s0);
        usleep(2000);
        clock_gettime(CLOCK_MONOTONIC, &s1);
        double late = us(s0, s1) - 2000; if (late > late_max) late_max = late; if (late > dl) late_miss++;
    }
    clock_gettime(CLOCK_MONOTONIC, &t1);
    qsort(v, n, sizeof *v, cmp);
    printf("probe: n=%d deadline=%.0fus met=%d/%d median=%.1fus p99=%.1fus max=%.1fus\n",
           n, dl, n - miss, n, v[n/2], v[(int)(n*0.99)], v[n-1]);
    printf("probe: wake-up lateness max=%.1fus, late beyond deadline=%d/%d, run took %.2fs\n",
           late_max, late_miss, n, us(t0, t1) / 1e6);
    return 0;
}
