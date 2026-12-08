/* cpuhog.c - simulated heavy AI inference load: N busy threads at a given priority.
 * Usage: cpuhog <threads> <priority> <seconds> */
#include <pthread.h>
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
static volatile int run = 1;
static void *spin(void *p) { (void)p; volatile unsigned long x = 0; while (run) x++; return NULL; }
int main(int argc, char **argv) {
    int n = argc > 1 ? atoi(argv[1]) : 4, prio = argc > 2 ? atoi(argv[2]) : 10, secs = argc > 3 ? atoi(argv[3]) : 30;
    pthread_attr_t at; pthread_attr_init(&at);
    pthread_attr_setinheritsched(&at, PTHREAD_EXPLICIT_SCHED);
    pthread_attr_setschedpolicy(&at, SCHED_RR);
    struct sched_param sp = { .sched_priority = prio }; pthread_attr_setschedparam(&at, &sp);
    pthread_t *t = calloc(n, sizeof *t);
    for (int i = 0; i < n; i++) if (pthread_create(&t[i], &at, spin, NULL) != 0) pthread_create(&t[i], NULL, spin, NULL);
    fprintf(stderr, "cpuhog: %d threads prio %d for %ds\n", n, prio, secs);
    sleep(secs); run = 0;
    for (int i = 0; i < n; i++) pthread_join(t[i], NULL);
    return 0;
}
