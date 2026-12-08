/*
 * sensor_sim.c - SYNTHETIC vaccine-fridge thermal model (no real patient/product data).
 * Reads actuator state from the gate, integrates a simple heat model, and feeds
 * "SENSOR <temp> <door>" back to the gate once per tick. Must run as the sensor uid.
 *
 * Model (per simulated second):
 *   dT = k_leak * (T_amb - T) * (door ? DOOR_FACTOR : 1)  -  comp * COOL_RATE
 * Cooling efficiency comes from /tmp/coldchain_fault (e.g. "0.3" = degraded compressor).
 * Door state comes from the file /tmp/coldchain_door ("1" = open) so a demo,
 * a test script or a micro:bit bridge can open/close the door.
 * Usage: sensor_sim [-t start_temp] [-x sim_seconds_per_tick] [-n ticks]
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>

#define DEV "/dev/coldchain/actuator"
#define T_AMB 25.0
#define K_LEAK 0.0004
#define DOOR_FACTOR 6.0
#define COOL_RATE 0.03

static int read_comp(void) {
    char buf[256] = {0}; int fd = open(DEV, O_RDONLY);
    if (fd < 0) return 1;
    int n = read(fd, buf, sizeof buf - 1); close(fd);
    if (n <= 0) return 1;
    char *p = strstr(buf, "comp="); return p ? atoi(p + 5) : 1;
}
static double read_eff(void) {   /* cooling efficiency 0..1 from /tmp/coldchain_fault (fault injection) */
    FILE *f = fopen("/tmp/coldchain_fault", "r"); double e = 1.0;
    if (f) { if (fscanf(f, "%lf", &e) != 1) e = 1.0; fclose(f); }
    return e;
}
static int read_door(void) {
    FILE *f = fopen("/tmp/coldchain_door", "r"); int d = 0;
    if (f) { if (fscanf(f, "%d", &d) != 1) d = 0; fclose(f); }
    return d ? 1 : 0;
}

int main(int argc, char **argv) {
    double T = 4.5; int x = 10; long ticks = -1; int opt;
    while ((opt = getopt(argc, argv, "t:x:n:")) != -1) {
        if (opt == 't') T = atof(optarg); else if (opt == 'x') x = atoi(optarg); else if (opt == 'n') ticks = atol(optarg);
    }
    for (long i = 0; ticks < 0 || i < ticks; i++) {
        int comp = read_comp(), door = read_door(); double eff = read_eff();
        for (int s = 0; s < x; s++)
            T += K_LEAK * (T_AMB - T) * (door ? DOOR_FACTOR : 1.0) - comp * COOL_RATE * eff;
        int fd = open(DEV, O_WRONLY);
        if (fd >= 0) { char line[64]; int n = snprintf(line, sizeof line, "SENSOR %.2f %d\n", T, door); if (write(fd, line, n) < 0) {} close(fd); }
        printf("t=%lds temp=%.2f door=%d comp=%d\n", i * x, T, door, comp); fflush(stdout);
        sleep(1);
    }
    return 0;
}
