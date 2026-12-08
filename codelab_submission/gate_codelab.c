#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/iofunc.h>
#include <sys/dispatch.h>
#include <sys/neutrino.h>
#include <pthread.h>
#include <sched.h>

#define PATHNAME "/dev/demo/actuator"

static resmgr_connect_funcs_t connect_funcs;
static resmgr_io_funcs_t io_funcs;
static iofunc_attr_t attr;

static int state = 1;            /* the actuator: 1 = cooling on (safe default) */
static uid_t operator_uid = 0;   /* only this uid may switch it off */

static int io_read(resmgr_context_t *ctp, io_read_t *msg, RESMGR_OCB_T *ocb) {
    int status = iofunc_read_verify(ctp, msg, ocb, NULL);
    if (status != EOK) return status;
    char buf[32];
    int len = snprintf(buf, sizeof buf, "state=%d\n", state);
    if (ocb->offset >= len) { _IO_SET_READ_NBYTES(ctp, 0); return EOK; }
    size_t n = len - ocb->offset;
    ocb->offset += n;
    _IO_SET_READ_NBYTES(ctp, n);
    SETIOV(ctp->iov, buf + ocb->offset - n, n);
    return _RESMGR_NPARTS(1);
}

static int io_write(resmgr_context_t *ctp, io_write_t *msg, RESMGR_OCB_T *ocb) {
    int status = iofunc_write_verify(ctp, msg, ocb, NULL);
    if (status != EOK) return status;
    size_t nbytes = _IO_WRITE_GET_NBYTES(msg);
    if (nbytes == 0 || nbytes > 31) return EINVAL;
    char buf[32];
    if (resmgr_msgget(ctp, buf, nbytes, sizeof(msg->i)) == -1) return errno;
    buf[nbytes] = '\0';
    buf[strcspn(buf, "\r\n")] = '\0';

    struct _client_info cinfo;
    uid_t uid = (uid_t)-1;
    if (ConnectClientInfo(ctp->info.scoid, &cinfo, 0) == EOK)
        uid = cinfo.cred.euid;                      /* identity from the kernel */

    int want;
    if (!strcmp(buf, "ON")) want = 1;
    else if (!strcmp(buf, "OFF")) want = 0;
    else return EINVAL;                             /* strict parsing: nothing else */

    if (want == 0 && uid != operator_uid) {
        fprintf(stderr, "gate: REJECT OFF from uid %d\n", (int)uid);
        return EACCES;                              /* the client sees the refusal */
    }
    state = want;
    fprintf(stderr, "gate: ACCEPT %s from uid %d\n", buf, (int)uid);
    _IO_SET_WRITE_NBYTES(ctp, nbytes);
    return EOK;
}

static int io_close_ocb(resmgr_context_t *ctp, void *reserved, RESMGR_OCB_T *ocb) {
    /* the client is gone; the actuator state belongs to the gate, so nothing to undo */
    return iofunc_close_ocb_default(ctp, reserved, ocb);
}

int main(void) {
    dispatch_t *dpp = dispatch_create();
    iofunc_func_init(_RESMGR_CONNECT_NFUNCS, &connect_funcs, _RESMGR_IO_NFUNCS, &io_funcs);
    io_funcs.read = io_read;
    io_funcs.write = io_write;
    io_funcs.close_ocb = io_close_ocb;
    struct sched_param sp = { .sched_priority = 40 };
    pthread_setschedparam(pthread_self(), SCHED_FIFO, &sp);
    iofunc_attr_init(&attr, S_IFCHR | 0666, NULL, NULL);

    resmgr_attr_t rattr;
    memset(&rattr, 0, sizeof rattr);
    rattr.nparts_max = 1;
    rattr.msg_max_size = 2048;
    if (resmgr_attach(dpp, &rattr, PATHNAME, _FTYPE_ANY, 0, &connect_funcs, &io_funcs, &attr) == -1) {
        perror("resmgr_attach");
        return 1;
    }
    dispatch_context_t *ctp = dispatch_context_alloc(dpp);
    for (;;) {
        ctp = dispatch_block(ctp);
        dispatch_handler(ctp);
    }
}
