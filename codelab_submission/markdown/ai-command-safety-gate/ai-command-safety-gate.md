author: SongT-50
summary: Let an AI propose actuator commands but never touch the actuator - build a QNX resource manager that decides every command with deterministic rules and kernel-checked identity.
id: ai-command-safety-gate
categories: QNX, resource manager, safety, AI
environments: Web
status: Published
feedback link: https://github.com/SongT-50/cold-chain-guardian/issues
tags: intermediate
featured: false

# Build a safety gate for AI commands with a QNX resource manager

## Overview
Duration: 2:00

AI models are getting good at deciding *what* a machine should do next. They are not good at guaranteeing that the decision is safe. In this codelab you will build a small QNX 8.0 **resource manager** that sits between an AI (or any other process) and an actuator:

- The gate **owns** the actuator. Nobody else can change it.
- Clients only **propose** a command by writing a line to `/dev/demo/actuator`.
- The gate accepts or rejects each line with **deterministic rules**.
- The gate decides privileges from the **client identity the kernel reports**, not from anything the client writes.
- If a client crashes, the actuator **keeps its last safe state**, because the state belongs to the gate.

```
  AI (uid 1000) ──PROPOSE──┐
                           ▼
  operator (uid 0) ──►  gate: /dev/demo/actuator  ──► actuator state
                        (rules + kernel-reported uid)
```

### What you'll learn
- `dispatch_create()`, `iofunc_func_init()`, `resmgr_attach()` and the dispatch loop
- Writing a custom `io_write` and `io_read` handler
- Getting a client's effective uid with `ConnectClientInfo()`
- Why `close_ocb` makes client death harmless
- Running the gate at `SCHED_FIFO` priority

### What you'll need
- QNX SDP 8.0 installed on your host (`qcc` on the path after sourcing `qnxsdp-env`)
- A QNX 8.0 target: the Quick Start Target Image in QEMU or on a Raspberry Pi 4/5
- SSH access to the target (`qnxuser` / `root`)

## Create the resource manager skeleton
Duration: 8:00

Create `gate.c`. The skeleton attaches a path and runs the dispatch loop:

```c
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

int main(void) {
    dispatch_t *dpp = dispatch_create();
    iofunc_func_init(_RESMGR_CONNECT_NFUNCS, &connect_funcs, _RESMGR_IO_NFUNCS, &io_funcs);
    /* handlers are added in the next steps */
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
```

Build for your target and copy it over:

```bash
qcc -Vgcc_ntox86_64 -o gate gate.c        # QEMU
qcc -Vgcc_ntoaarch64le -o gate gate.c     # Raspberry Pi
scp gate qnxuser@<target>:/tmp/
```

Run it as root (attaching a path needs the pathspace ability) and check the device exists:

```bash
su root -c "/tmp/gate &"
ls -l /dev/demo/
```

## Report the state with io_read
Duration: 5:00

Add a read handler so anyone can see the actuator state:

```c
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
```

Register it in `main()` after `iofunc_func_init()`:

```c
io_funcs.read = io_read;
```

Rebuild, restart the gate and try `cat /dev/demo/actuator`.

## Decide proposals with io_write and kernel-checked identity
Duration: 10:00

This is the heart of the gate. A client writes `ON` or `OFF`. The gate asks the **kernel** who the client is, then applies the rule: *only the operator may switch cooling off*.

```c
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
```

Register it:

```c
io_funcs.write = io_write;
```

Positive
: Never trust a label the client writes ("I am the operator"). The kernel already knows which process is talking to you, so ask it.

## Prove it: a client that lies
Duration: 5:00

Restart the gate as root, then act as an unprivileged "AI" (`qnxuser`, uid 1000):

```bash
qnxuser$ cat /dev/demo/actuator
state=1
qnxuser$ echo OFF > /dev/demo/actuator
sh: cannot write: Permission denied
qnxuser$ cat /dev/demo/actuator
state=1
```

Now as the operator (root, uid 0):

```bash
root# echo OFF > /dev/demo/actuator
root# cat /dev/demo/actuator
state=0
```

The AI's proposal was refused, the operator's was accepted, and the decision came from the kernel-reported uid.

## Kill the client, keep the state
Duration: 5:00

Because the actuator state lives in the gate, a crashing client cannot leave it half-changed. Make that explicit with a `close_ocb` handler that does nothing to the state:

```c
static int io_close_ocb(resmgr_context_t *ctp, void *reserved, RESMGR_OCB_T *ocb) {
    /* the client is gone; the actuator state belongs to the gate, so nothing to undo */
    return iofunc_close_ocb_default(ctp, reserved, ocb);
}
/* in main(): io_funcs.close_ocb = io_close_ocb; */
```

Try it: hold the device open in a background shell, then kill it with `SIGKILL`:

```bash
qnxuser$ ( exec 3>/dev/demo/actuator; echo ON >&3; sleep 60 ) & sleep 1; kill -9 $!
qnxuser$ cat /dev/demo/actuator
state=1
```

## Give the gate a real-time priority
Duration: 3:00

The gate must answer even when an AI model is using every core. Raise its scheduling priority at start-up:

```c
struct sched_param sp = { .sched_priority = 40 };
pthread_setschedparam(pthread_self(), SCHED_FIFO, &sp);
```

There is a QNX subtlety. By default a server thread **inherits the priority of the client it is serving**: while the gate handles a message from the AI at priority 10, it runs at 10, not 40. That is usually what you want (no priority inversion), but for a safety owner it means a low-priority client sets the pace of the gate's work. Create the channel yourself with a fixed priority and hand it to the dispatch layer:

```c
int chid = ChannelCreate(_NTO_CHF_FIXED_PRIORITY | _NTO_CHF_DISCONNECT | _NTO_CHF_UNBLOCK);
dispatch_t *dpp = dispatch_create_channel(chid, 0);   /* instead of dispatch_create() */
```

Now the gate handles every message at its own priority (40), whoever sent it. Run your heavy "AI" work at the default priority (10); the gate's replies stay prompt because it outranks the AI in the scheduler and keeps that rank while serving it.

## Next steps
Duration: 2:00

- Restart crashed clients automatically with **SLM** (System Launch and Monitor) and give each one its own uid with `<SLM:user>`.
- Add real rules: ranges, rate limits, interlocks (e.g. no fan while a door is open).
- Log every decision so an auditor can replay it.
- Use **security policies** (`secpol`) so only the gate's type may open the hardware device at all.

A complete example with a temperature sensor, an AI forecaster, a dashboard and SLM configuration: https://github.com/SongT-50/cold-chain-guardian
