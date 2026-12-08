/* runas.c - start a program under a given uid/gid (drops root). Used to give the
 * AI predictor and the controller their own identities so the gate can tell them apart.
 * Usage (as root): runas <uid> <program> [args...] */
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int main(int argc, char **argv) {
    if (argc < 3) { fprintf(stderr, "usage: runas <uid> <program> [args...]\n"); return 2; }
    uid_t u = (uid_t)atoi(argv[1]);
    if (setgid(u) != 0 || setuid(u) != 0) { perror("runas: setuid"); return 1; }
    execvp(argv[2], &argv[2]);
    perror("runas: exec"); return 1;
}
