/*
 * sensor_serial.c - REAL sensor feed from a micro:bit over USB serial (QNX devc-serusb).
 * Reads lines "CCG,<temp>,<light>,<seq>" and writes "SENSOR <temp+offset> <door>" to the gate.
 * door = light > threshold (the fridge lamp turns on when the door opens). Runs as the sensor uid.
 * If no line arrives for 5 s the gate is told nothing new; the gate keeps its last state and the
 * dashboard shows the reading going stale (no invented data).
 * Usage: sensor_serial [-d /dev/serusb1] [-o temp_offset] [-l light_threshold]
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <termios.h>

int main(int argc, char **argv) {
    const char *dev = "/dev/serusb1"; double off = 0.0; int lth = 40, opt;
    while ((opt = getopt(argc, argv, "d:o:l:")) != -1) {
        if (opt == 'd') dev = optarg; else if (opt == 'o') off = atof(optarg); else if (opt == 'l') lth = atoi(optarg);
    }
    FILE *in = NULL;
    for (;;) {
        if (!in) {
            int fd = open(dev, O_RDONLY | O_NOCTTY);
            if (fd < 0) { perror(dev); sleep(2); continue; }
            struct termios tio; if (tcgetattr(fd, &tio) == 0) { cfsetispeed(&tio, B115200); cfsetospeed(&tio, B115200); tio.c_lflag &= ~(ICANON | ECHO); tio.c_lflag |= ICANON; tcsetattr(fd, TCSANOW, &tio); }
            in = fdopen(fd, "r"); fprintf(stderr, "sensor_serial: reading %s (offset %.2f, light>%d = door open)\n", dev, off, lth);
        }
        char line[128];
        if (!fgets(line, sizeof line, in)) { fclose(in); in = NULL; sleep(1); continue; }
        double t; int l, seq;
        if (sscanf(line, "CCG,%lf,%d,%d", &t, &l, &seq) != 3) continue;
        int door = l > lth;
        int g = open("/dev/coldchain/actuator", O_WRONLY);
        if (g >= 0) { char out[64]; int n = snprintf(out, sizeof out, "SENSOR %.2f %d\n", t + off, door); if (write(g, out, n) < 0) {} close(g); }
        printf("seq=%d temp=%.2f light=%d door=%d\n", seq, t + off, l, door); fflush(stdout);
    }
}
