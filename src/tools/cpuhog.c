/* cpuhog.c - simulated heavy AI inference load: N busy threads at a given priority.
 * Usage: cpuhog <threads> <priority> <seconds> */
#include <pthread.h>
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
static volatile int run = 1;
static volatile unsigned long cnt[64];
static void *spin(void *p) { long i = (long)p; while (run) cnt[i & 63]++; return NULL; }
int main(int argc, char **argv) {
    int n = argc > 1 ? atoi(argv[1]) : 4, prio = argc > 2 ? atoi(argv[2]) : 10, secs = argc > 3 ? atoi(argv[3]) : 30;
    /* The timer (this main thread) must sit above the busy threads, or a high-priority
     * load on every core would never wake it up to stop. */
    struct sched_param mp = { .sched_priority = prio + 1 };
    pthread_setschedparam(pthread_self(), SCHED_FIFO, &mp);
    pthread_attr_t at; pthread_attr_init(&at);
    pthread_attr_setinheritsched(&at, PTHREAD_EXPLICIT_SCHED);
    pthread_attr_setschedpolicy(&at, SCHED_RR);
    struct sched_param sp = { .sched_priority = prio }; pthread_attr_setschedparam(&at, &sp);
    pthread_t *t = calloc(n, sizeof *t);
    int made = 0, rc = 0;
    for (int i = 0; i < n; i++) { rc = pthread_create(&t[i], &at, spin, (void *)(long)i); if (rc == 0) made++; else pthread_create(&t[i], NULL, spin, (void *)(long)i); }
    int pol; struct sched_param got; pthread_getschedparam(t[0], &pol, &got);
    fprintf(stderr, "cpuhog: %d threads for %ds, %d/%d at requested prio %d (last rc %d), thread 0 runs at %d\n",
            n, secs, made, n, prio, rc, got.sched_priority);
    sleep(secs); run = 0;
    for (int i = 0; i < n; i++) pthread_join(t[i], NULL);
    unsigned long tot = 0; for (int i = 0; i < n && i < 64; i++) tot += cnt[i];
    fprintf(stderr, "cpuhog: done, %.1f M loop iterations per thread-second\n", tot / 1e6 / n / secs);
    return 0;
}
