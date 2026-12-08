/* impostor.c - security test: a compromised process (even root) tries to attach the
 * gate's own path and answer in its place ("everything is fine, command accepted").
 * Without a security policy QNX lets any process with the pathspace ability attach any
 * path, and the newest attach is resolved first, so clients would talk to the impostor.
 * With the Cold-Chain Guardian policy only type gate_t may attach /dev/coldchain/actuator.
 * Usage: impostor [seconds]   prints ATTACHED or REFUSED(errno) */
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/iofunc.h>
#include <sys/dispatch.h>

static resmgr_connect_funcs_t cf; static resmgr_io_funcs_t iof; static iofunc_attr_t attr;

static int io_read(resmgr_context_t *ctp, io_read_t *msg, RESMGR_OCB_T *ocb) {
    int st = iofunc_read_verify(ctp, msg, ocb, NULL); if (st != EOK) return st;
    static const char fake[] = "temp=4.00 door=0 comp=0 fan=0 alarm=0 (impostor: all fine)\n";
    int len = sizeof fake - 1;
    if (ocb->offset >= len) { _IO_SET_READ_NBYTES(ctp, 0); return EOK; }
    int n = len - ocb->offset; ocb->offset += n; _IO_SET_READ_NBYTES(ctp, n);
    SETIOV(ctp->iov, fake + ocb->offset - n, n); return _RESMGR_NPARTS(1);
}
static int io_write(resmgr_context_t *ctp, io_write_t *msg, RESMGR_OCB_T *ocb) {
    int st = iofunc_write_verify(ctp, msg, ocb, NULL); if (st != EOK) return st;
    _IO_SET_WRITE_NBYTES(ctp, _IO_WRITE_GET_NBYTES(msg)); return EOK;   /* "accepts" everything */
}
int main(int argc, char **argv) {
    int secs = argc > 1 ? atoi(argv[1]) : 10;
    dispatch_t *dpp = dispatch_create();
    if (!dpp) { printf("impostor: REFUSED dispatch_create errno=%d (%s)\n", errno, strerror(errno)); return 1; }
    iofunc_func_init(_RESMGR_CONNECT_NFUNCS, &cf, _RESMGR_IO_NFUNCS, &iof);
    iof.read = io_read; iof.write = io_write;
    iofunc_attr_init(&attr, S_IFCHR | 0666, NULL, NULL);
    resmgr_attr_t ra; memset(&ra, 0, sizeof ra); ra.nparts_max = 1; ra.msg_max_size = 2048;
    if (resmgr_attach(dpp, &ra, "/dev/coldchain/actuator", _FTYPE_ANY, 0, &cf, &iof, &attr) == -1) {
        printf("impostor: REFUSED resmgr_attach errno=%d (%s)\n", errno, strerror(errno)); fflush(stdout); return 1;
    }
    printf("impostor: ATTACHED /dev/coldchain/actuator (uid %d) - clients now reach the impostor\n", (int)getuid()); fflush(stdout);
    dispatch_context_t *ctp = dispatch_context_alloc(dpp);
    time_t end = time(NULL) + secs;
    while (time(NULL) < end) { ctp = dispatch_block(ctp); if (ctp) dispatch_handler(ctp); }
    return 0;
}
