/* demo_dev.c - a tiny resource manager standing in for real hardware.
 * Anyone allowed to open /dev/demo/actuator can write a command; it is printed and counted. */
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/iofunc.h>
#include <sys/dispatch.h>

static resmgr_connect_funcs_t cf;
static resmgr_io_funcs_t iof;
static iofunc_attr_t attr;
static int writes;

static int io_write(resmgr_context_t *ctp, io_write_t *msg, RESMGR_OCB_T *ocb) {
    int st = iofunc_write_verify(ctp, msg, ocb, NULL);
    if (st != EOK) return st;
    size_t n = _IO_WRITE_GET_NBYTES(msg);
    char buf[128] = {0};
    resmgr_msgread(ctp, buf, n < sizeof buf - 1 ? n : sizeof buf - 1, sizeof msg->i);
    struct _client_info *ci;
    ConnectClientInfoExt(ctp->info.scoid, &ci, 0);
    printf("demo_dev: write #%d from uid %d: %s", ++writes, ci ? (int)ci->cred.euid : -1, buf);
    fflush(stdout);
    ClientInfoExtFree(&ci);
    _IO_SET_WRITE_NBYTES(ctp, n);
    return EOK;
}

int main(void) {
    dispatch_t *dpp = dispatch_create();
    iofunc_func_init(_RESMGR_CONNECT_NFUNCS, &cf, _RESMGR_IO_NFUNCS, &iof);
    iof.write = io_write;
    iofunc_attr_init(&attr, S_IFCHR | 0666, NULL, NULL);
    if (resmgr_attach(dpp, NULL, "/dev/demo/actuator", _FTYPE_ANY, 0, &cf, &iof, &attr) == -1) {
        perror("demo_dev: resmgr_attach"); return 1;
    }
    printf("demo_dev: /dev/demo/actuator ready\n"); fflush(stdout);
    dispatch_context_t *ctp = dispatch_context_alloc(dpp);
    for (;;) { ctp = dispatch_block(ctp); dispatch_handler(ctp); }
}
