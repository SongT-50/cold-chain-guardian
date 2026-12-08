/*
 * control.c - baseline thermostat controller (the "boring but safe" controller).
 * It only PROPOSES; the gate decides. Runs unprivileged (its own uid).
 *   temp > 5.0 and comp off  -> PROPOSE control COMP 1
 *   temp < 3.5 and comp on   -> PROPOSE control COMP 0
 *   door closed and fan off  -> PROPOSE control FAN 1
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>

#define DEV "/dev/coldchain/actuator"

static double field(const char *s, const char *k) { const char *p = strstr(s, k); return p ? atof(p + strlen(k)) : 0; }

static void propose(const char *act, int v) {
    int fd = open(DEV, O_WRONLY); if (fd < 0) return;
    char line[64]; int n = snprintf(line, sizeof line, "PROPOSE control %s %d\n", act, v);
    int r = write(fd, line, n);
    printf("control: %s %d -> %s\n", act, v, r == n ? "ACCEPT" : strerror(errno)); fflush(stdout);
    close(fd);
}

int main(void) {
    for (;;) {
        char buf[256] = {0}; int fd = open(DEV, O_RDONLY);
        if (fd >= 0) { if (read(fd, buf, sizeof buf - 1) < 0) buf[0] = 0; close(fd); }
        double t = field(buf, "temp="); int comp = (int)field(buf, "comp="), fan = (int)field(buf, "fan="), door = (int)field(buf, "door=");
        if (t > 5.0 && !comp) propose("COMP", 1);
        else if (t < 3.5 && comp) propose("COMP", 0);
        if (!door && !fan) propose("FAN", 1);
        sleep(1);
    }
}
