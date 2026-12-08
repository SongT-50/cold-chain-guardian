/* typed.c - run a command under a security-policy type (and optionally a uid).
 * `on -T` resolves type names from /proc/boot/secpol.bin, which is read-only in the boot
 * image; this launcher reads the names from the policy file we pushed instead.
 * Usage: typed <policy.bin> <type_t> <uid|-> <command> [args...] */
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <secpol/secpol.h>

int main(int argc, char **argv) {
    if (argc < 5) { fprintf(stderr, "usage: typed <policy.bin> <type> <uid|-> cmd [args]\n"); return 2; }
    secpol_file_t *h = secpol_open(argv[1], 0);
    if (!h) { fprintf(stderr, "typed: cannot open %s: %s\n", argv[1], strerror(errno)); return 1; }
    uint32_t id = secpol_get_type_id(h, argv[2]);
    if (secpol_set_type_id(id) == -1) { fprintf(stderr, "typed: set type %s (%u): %s\n", argv[2], id, strerror(errno)); return 1; }
    secpol_close(h);
    if (strcmp(argv[3], "-") != 0) {
        int uid = atoi(argv[3]);
        if (setgid(uid) == -1 || setuid(uid) == -1) { perror("typed: setuid"); return 1; }
    }
    execvp(argv[4], &argv[4]);
    perror("typed: exec"); return 127;
}
