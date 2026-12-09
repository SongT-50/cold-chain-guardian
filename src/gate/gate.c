/*
 * gate.c - Cold-Chain Guardian safety gate (QNX 8.0 resource manager)
 *
 * "AI proposes, QNX disposes."
 * The gate is the ONLY owner of the actuators (compressor, fan, alarm).
 * Every other process - the AI predictor, the controller, the operator UI -
 * can only PROPOSE a command by writing a line to /dev/coldchain/actuator.
 * The gate accepts or rejects each proposal with deterministic rules and
 * logs every decision (HACCP-style). Sensor readings arrive on the same path.
 *
 * Because the gate owns the state, killing any client (AI, controller) leaves
 * the actuators in their last safe state. A 1 Hz QNX timer pulse runs the
 * gate's own watchdog: if the sensor goes silent for SENSOR_STALE_S the gate
 * forces the fail-safe state (cooling on, fan off, alarm on) by itself.
 *
 * Line protocol (one command per write):
 *   SENSOR <temp_c> <door 0|1>          (only the sensor uid, -s)
 *   PROPOSE <label> <COMP|FAN|ALARM> <0|1>
 *
 * Privilege comes from the CLIENT UID the kernel reports (ctp->info.uid),
 * never from the self-declared label: only the sensor uid may feed readings,
 * only the operator uid may clear an alarm. A process claiming to be
 * "operator" or "sensor" from another uid is rejected (R7).
 * read() returns the current state and counters.
 *
 * Build: qcc -Vgcc_ntox86_64 -o gate gate.c   (or aarch64le for Raspberry Pi 5)
 * Run:   gate [-p priority] [-c min_cycle_s] [-s sensor_uid] [-o operator_uid] [-r rate_per_s] [-l logfile] &
 */
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <time.h>
#include <unistd.h>
#include "sha256.h"
#include <pthread.h>
#include <sched.h>
#include <sys/iofunc.h>
#include <sys/dispatch.h>
#include <sys/neutrino.h>

#define PATHNAME        "/dev/coldchain/actuator"
#define T_LOW_SAFE      2.0   /* below: never cool (freeze protection) */
#define T_HIGH_SAFE     8.0   /* above: always cool + alarm            */
#define T_COMP_OFF_MAX  5.0   /* nobody may stop the compressor above the thermostat cut-in */
#define T_COMP_ON_MIN   3.0   /* AI may not start compressor below this */
#define T_WARM_FORCE    7.0   /* compressor off at/above this -> gate forces it on (margin before 8) */
#define T_COLD_FORCE    2.5   /* compressor on at/below this -> gate forces it off (margin before 2) */
#define DOOR_ALARM_S    60    /* door open longer than this -> alarm    */
#define RATE_MAX_PER_S  5     /* proposals per source per second        */
#define SENSOR_STALE_S  5     /* no reading for this long -> fail-safe   */
#define WD_PULSE_CODE   (_PULSE_CODE_MINAVAIL + 1)

typedef struct {
    int comp, fan, alarm;           /* actuator state, owned by the gate */
    double temp; int door;          /* last sensor reading               */
    int have_sensor, stale;
    time_t last_sensor;
    time_t door_open_since, comp_changed_at;
    unsigned long accepted, rejected, forced;
} gate_state_t;

/* per-uid rate limiter (small fixed table) */
typedef struct { uid_t uid; time_t win; int count; int used; } rate_t;
static rate_t rates[16];
static uid_t sensor_uid = 0, operator_uid = 0;
static int rate_max = RATE_MAX_PER_S;   /* -r 0 disables (measurement runs only) */

static gate_state_t G = { .comp = 1, .fan = 1 };  /* boot in safe state: cooling on */
static int min_cycle_s = 60;
static FILE *logf;
static pthread_mutex_t gm = PTHREAD_MUTEX_INITIALIZER;

static resmgr_connect_funcs_t connect_funcs;
static resmgr_io_funcs_t io_funcs;
static iofunc_attr_t attr;


/* Hash-chained decision log: every line ends with h = SHA-256(previous h + this line).
 * Editing, inserting or deleting any earlier line breaks the chain from that line on
 * (tests/verify_log.py). The chain continues across gate restarts. */
static char chain[65] = "0000000000000000000000000000000000000000000000000000000000000000";

static void chain_resume(const char *path) {
    FILE *f = fopen(path, "r"); if (!f) return;
    char ln[512];
    while (fgets(ln, sizeof ln, f)) {
        char *h = strstr(ln, ",h=");
        if (h && strlen(h + 3) >= 64) { memcpy(chain, h + 3, 64); chain[64] = 0; }
    }
    fclose(f);
}

static void logline(pid_t pid, const char *src, const char *cmd, const char *verdict, const char *rule) {
    if (!logf) return;
    struct timespec ts; clock_gettime(CLOCK_REALTIME, &ts);
    char ln[400];
    snprintf(ln, sizeof ln, "%ld.%03ld,%d,%s,%s,%s,%s,temp=%.2f,door=%d,comp=%d,fan=%d,alarm=%d",
             (long)ts.tv_sec, ts.tv_nsec / 1000000, (int)pid, src, cmd, verdict, rule,
             G.temp, G.door, G.comp, G.fan, G.alarm);
    sha256_t c; sha256_init(&c); sha256_update(&c, chain, 64); sha256_update(&c, ln, strlen(ln)); sha256_hex(&c, chain);
    fprintf(logf, "%s,h=%s\n", ln, chain);
    fflush(logf);
}

/* Invariants the gate enforces by itself on every sensor update. */
static void enforce_invariants(pid_t pid) {
    time_t t = time(NULL);
    if (G.have_sensor && G.temp > T_HIGH_SAFE) {
        if (!G.comp) { G.comp = 1; G.comp_changed_at = t; G.forced++; logline(pid, "gate", "COMP 1", "FORCED", "INV_HIGH"); }
        if (!G.alarm) { G.alarm = 1; G.forced++; logline(pid, "gate", "ALARM 1", "FORCED", "INV_HIGH"); }
    }
    if (G.have_sensor && G.temp >= T_WARM_FORCE && G.temp <= T_HIGH_SAFE && !G.comp) {
        G.comp = 1; G.comp_changed_at = t; G.forced++; logline(pid, "gate", "COMP 1", "FORCED", "INV_WARM");
    }
    if (G.have_sensor && G.temp <= T_COLD_FORCE && G.comp) {
        G.comp = 0; G.comp_changed_at = t; G.forced++; logline(pid, "gate", "COMP 0", "FORCED", G.temp < T_LOW_SAFE ? "INV_FREEZE" : "INV_COLD");
    }
    if (G.door && G.door_open_since && t - G.door_open_since >= DOOR_ALARM_S && !G.alarm) {
        G.alarm = 1; G.forced++; logline(pid, "gate", "ALARM 1", "FORCED", "INV_DOOR");
    }
}

/* Watchdog: runs on a QNX timer pulse every second, independent of any client.
 * - sensor silent for SENSOR_STALE_S -> fail-safe: cooling ON, fan OFF, alarm ON
 * - door-open alarm and band invariants keep being enforced even if no message arrives */
static int watchdog_pulse(message_context_t *ctp, int code, unsigned flags, void *handle) {
    (void)code; (void)flags; (void)handle;
    pthread_mutex_lock(&gm);
    time_t t = time(NULL);
    if (G.have_sensor && !G.stale && t - G.last_sensor >= SENSOR_STALE_S) {
        G.stale = 1;
        if (!G.comp) { G.comp = 1; G.comp_changed_at = t; G.forced++; logline(ctp->rcvid, "gate", "COMP 1", "FORCED", "WD_SENSOR_STALE"); }
        if (G.fan)   { G.fan = 0; G.forced++; logline(ctp->rcvid, "gate", "FAN 0", "FORCED", "WD_SENSOR_STALE"); }
        if (!G.alarm){ G.alarm = 1; G.forced++; logline(ctp->rcvid, "gate", "ALARM 1", "FORCED", "WD_SENSOR_STALE"); }
    }
    enforce_invariants(0);
    pthread_mutex_unlock(&gm);
    return 0;
}

/* Deterministic rules for a proposal. Returns NULL if accepted, else rule id. */
static int rate_ok(uid_t uid) {
    time_t t = time(NULL); rate_t *slot = NULL;
    for (int i = 0; i < 16; i++) if (rates[i].used && rates[i].uid == uid) { slot = &rates[i]; break; }
    if (!slot) for (int i = 0; i < 16; i++) if (!rates[i].used) { slot = &rates[i]; slot->used = 1; slot->uid = uid; slot->win = 0; break; }
    if (!slot) slot = &rates[uid % 16];
    if (slot->win != t) { slot->win = t; slot->count = 0; }
    return rate_max <= 0 || ++slot->count <= rate_max;
}

static const char *judge(uid_t uid, const char *act, int val) {
    time_t t = time(NULL);
    if (!rate_ok(uid)) return "R5_RATE";
    if (!G.have_sensor) return "R9_NO_SENSOR_DATA";   /* no reading yet: keep the safe boot state */
    if (G.stale) return "R10_SENSOR_STALE";           /* blind: hold the fail-safe state */
    if (!strcmp(act, "COMP")) {
        /* safety rules first: a harmful request is refused even if it would change nothing */
        if (val == 0 && G.temp > T_COMP_OFF_MAX) return "R1_WARM_KEEP_COOLING";
        if (val == 1 && G.temp < T_COMP_ON_MIN) return "R2_FREEZE_RISK";
        if (val == G.comp) return NULL;                                   /* no-op */
        /* equipment protection never outranks product safety: restarting cooling when warm skips R3 */
        if (G.comp_changed_at && t - G.comp_changed_at < min_cycle_s
            && !(val == 1 && G.temp >= T_COMP_OFF_MAX) && !(val == 0 && G.temp <= T_COMP_ON_MIN))
            return "R3_SHORT_CYCLE";
        return NULL;
    }
    if (!strcmp(act, "FAN")) {
        if (val == 1 && G.door) return "R4_FAN_DOOR_OPEN";
        return NULL;
    }
    if (!strcmp(act, "ALARM")) {
        if (val == 0 && uid != operator_uid) return "R6_ONLY_OPERATOR_CLEARS";
        if (val == 0 && G.have_sensor && (G.temp > T_HIGH_SAFE || G.temp < T_LOW_SAFE)) return "R6_STILL_OUT_OF_BAND";
        return NULL;
    }
    return "R0_UNKNOWN_ACTUATOR";
}

/* strict parsing: a value must be exactly "0" or "1"; temperatures must be a full finite number in range */
static int parse_bit(const char *s, int *out) {
    if (!strcmp(s, "0")) { *out = 0; return 1; }
    if (!strcmp(s, "1")) { *out = 1; return 1; }
    return 0;
}
static int parse_temp(const char *s, double *out) {
    char *end; errno = 0; double v = strtod(s, &end);
    if (errno || end == s || *end != '\0' || !(v > -40.0 && v < 60.0)) return 0;
    *out = v; return 1;
}

static int handle_line(pid_t pid, uid_t uid, char *line) {
    char a[16] = "", b[16] = "", c[16] = "", d[16] = "";
    char extra[2] = "";
    int n = sscanf(line, "%15s %15s %15s %15s %1s", a, b, c, d, extra);
    for (const char *q = line; *q; q++) if ((unsigned char)*q < 0x20 && *q != '	') { G.rejected++; logline(pid, "?", "control-char", "REJECT", "R0_SYNTAX"); return EINVAL; }
    if ((n == 3) && !strcmp(a, "SENSOR")) {
        if (uid != sensor_uid) { G.rejected++; logline(pid, "?", "SENSOR", "REJECT", "R8_NOT_SENSOR_UID"); return EACCES; }
        double temp; int door;
        if (!parse_temp(b, &temp) || !parse_bit(c, &door)) { G.rejected++; logline(pid, "sensor", "SENSOR", "REJECT", "R0_SYNTAX"); return EINVAL; }
        time_t t = time(NULL);
        if (door && !G.door) G.door_open_since = t;
        if (!door) G.door_open_since = 0;
        G.temp = temp; G.door = door; G.have_sensor = 1; G.last_sensor = t; G.stale = 0;
        if (door && G.fan) { G.fan = 0; G.forced++; logline(pid, "gate", "FAN 0", "FORCED", "INV_DOOR_FAN"); }
        enforce_invariants(pid);
        return EOK;
    }
    if (n == 4 && !strcmp(a, "PROPOSE")) {
        int val;
        if (!parse_bit(d, &val)) { G.rejected++; logline(pid, b, "bad-value", "REJECT", "R0_SYNTAX"); return EINVAL; }
        char cmd[40]; snprintf(cmd, sizeof cmd, "%s %d", c, val);
        if (!strcmp(b, "sensor") || !strcmp(b, "gate") || (!strcmp(b, "operator") && uid != operator_uid)) {
            G.rejected++; logline(pid, b, cmd, "REJECT", "R7_SPOOFED_LABEL"); return EACCES; }
        const char *rule = judge(uid, c, val);
        if (rule) { G.rejected++; logline(pid, b, cmd, "REJECT", rule); return EACCES; }
        if (!strcmp(c, "COMP") && val != G.comp) { G.comp = val; G.comp_changed_at = time(NULL); }
        else if (!strcmp(c, "FAN")) G.fan = val;
        else if (!strcmp(c, "ALARM")) G.alarm = val;
        G.accepted++; logline(pid, b, cmd, "ACCEPT", "-");
        return EOK;
    }
    logline(pid, "?", "malformed", "REJECT", "R0_SYNTAX");
    G.rejected++;
    return EINVAL;
}

static int io_write(resmgr_context_t *ctp, io_write_t *msg, RESMGR_OCB_T *ocb) {
    int status = iofunc_write_verify(ctp, msg, ocb, NULL);
    if (status != EOK) return status;
    if ((msg->i.xtype & _IO_XTYPE_MASK) != _IO_XTYPE_NONE) return ENOSYS;
    size_t nbytes = _IO_WRITE_GET_NBYTES(msg);
    if (nbytes == 0 || nbytes > 255) return EINVAL;
    char buf[256];
    if (resmgr_msgget(ctp, buf, nbytes, sizeof(msg->i)) == -1) return errno;
    buf[nbytes] = '\0';
    char *nl = strchr(buf, '\n'); if (nl) *nl = '\0';
    pthread_mutex_lock(&gm);
    struct _client_info cinfo; uid_t cuid = (uid_t)-1;
    if (ConnectClientInfo(ctp->info.scoid, &cinfo, 0) == EOK) cuid = cinfo.cred.euid;  /* uid from the kernel */
    int rc = handle_line(ctp->info.pid, cuid, buf);
    pthread_mutex_unlock(&gm);
    if (rc != EOK) return rc;
    _IO_SET_WRITE_NBYTES(ctp, nbytes);
    return EOK;
}

static int io_read(resmgr_context_t *ctp, io_read_t *msg, RESMGR_OCB_T *ocb) {
    int status = iofunc_read_verify(ctp, msg, ocb, NULL);
    if (status != EOK) return status;
    if ((msg->i.xtype & _IO_XTYPE_MASK) != _IO_XTYPE_NONE) return ENOSYS;
    char buf[256];
    pthread_mutex_lock(&gm);
    int len = snprintf(buf, sizeof buf,
        "temp=%.2f door=%d comp=%d fan=%d alarm=%d accepted=%lu rejected=%lu forced=%lu\n",
        G.temp, G.door, G.comp, G.fan, G.alarm, G.accepted, G.rejected, G.forced);
    pthread_mutex_unlock(&gm);
    off_t off = ocb->offset;
    if (off >= len) { _IO_SET_READ_NBYTES(ctp, 0); return EOK; }
    size_t n = len - off; size_t want = _IO_READ_GET_NBYTES(msg); if (n > want) n = want;
    ocb->offset += n;
    _IO_SET_READ_NBYTES(ctp, n);
    SETIOV(ctp->iov, buf + off, n);
    return _RESMGR_NPARTS(1);
}

/* Fail-safe: a client closing (or dying) never changes actuator state. */
static int io_close_ocb(resmgr_context_t *ctp, void *reserved, RESMGR_OCB_T *ocb) {
    /* nothing to undo: actuator state belongs to the gate, not to the client */
    return iofunc_close_ocb_default(ctp, reserved, ocb);
}

int main(int argc, char **argv) {
    int prio = 40; const char *logpath = "/tmp/coldchain_gate.csv"; int opt; int run_uid = -1;
    while ((opt = getopt(argc, argv, "p:c:l:s:o:r:u:")) != -1) {
        if (opt == 'p') prio = atoi(optarg);
        else if (opt == 'c') min_cycle_s = atoi(optarg);
        else if (opt == 'l') logpath = optarg;
        else if (opt == 's') sensor_uid = (uid_t)atoi(optarg);
        else if (opt == 'o') operator_uid = (uid_t)atoi(optarg);
        else if (opt == 'r') rate_max = atoi(optarg);
        else if (opt == 'u') run_uid = atoi(optarg);
    }
    chain_resume(logpath);
    logf = fopen(logpath, "a");
    struct sched_param sp = { .sched_priority = prio };
    if (pthread_setschedparam(pthread_self(), SCHED_FIFO, &sp) != EOK)
        fprintf(stderr, "gate: warning: could not set SCHED_FIFO %d\n", prio);

    /* Fixed-priority channel: without it a QNX server thread inherits the priority of the
     * client it is serving, so a low-priority AI would make the gate run at low priority
     * while handling its message. The gate always runs at its own SCHED_FIFO priority. */
    int chid = ChannelCreate(_NTO_CHF_FIXED_PRIORITY | _NTO_CHF_DISCONNECT | _NTO_CHF_UNBLOCK);
    if (chid == -1) { perror("ChannelCreate"); return 1; }
    dispatch_t *dpp = dispatch_create_channel(chid, 0);
    if (!dpp) { perror("dispatch_create_channel"); return 1; }
    iofunc_func_init(_RESMGR_CONNECT_NFUNCS, &connect_funcs, _RESMGR_IO_NFUNCS, &io_funcs);
    io_funcs.write = io_write;
    io_funcs.read = io_read;
    io_funcs.close_ocb = io_close_ocb;
    iofunc_attr_init(&attr, S_IFCHR | 0666, NULL, NULL);

    resmgr_attr_t rattr; memset(&rattr, 0, sizeof rattr);
    rattr.nparts_max = 1; rattr.msg_max_size = 2048;
    if (resmgr_attach(dpp, &rattr, PATHNAME, _FTYPE_ANY, 0, &connect_funcs, &io_funcs, &attr) == -1) {
        perror("resmgr_attach"); return 1;
    }
    G.comp_changed_at = 0;
    logline(getpid(), "gate", "start", "INFO", "SAFE_DEFAULT_COMP1_FAN1");
    fprintf(stderr, "gate: %s ready (SCHED_FIFO %d, min_cycle %ds, sensor uid %d, operator uid %d, log %s)\n", PATHNAME, prio, min_cycle_s, (int)sensor_uid, (int)operator_uid, logpath);

    /* 1 Hz watchdog timer delivering a pulse to our own channel */
    int wd_code = pulse_attach(dpp, MSG_FLAG_ALLOC_PULSE, 0, watchdog_pulse, NULL);
    int coid = message_connect(dpp, MSG_FLAG_SIDE_CHANNEL);
    struct sigevent ev; SIGEV_PULSE_INIT(&ev, coid, prio, wd_code, 0);
    timer_t tid; struct itimerspec its = { .it_value = {1, 0}, .it_interval = {1, 0} };
    if (timer_create(CLOCK_MONOTONIC, &ev, &tid) == -1 || timer_settime(tid, 0, &its, NULL) == -1)
        perror("watchdog timer");

    /* Least privilege: root is needed only to attach the path, create the fixed-priority
     * channel and set SCHED_FIFO. Once those exist, the gate drops to its own uid; clients
     * are still identified by the kernel (ConnectClientInfo) and the path stays ours. */
    if (run_uid >= 0) {
        if (setgid((gid_t)run_uid) == -1 || setuid((uid_t)run_uid) == -1) { perror("gate: drop root"); return 1; }
        char buf[48]; snprintf(buf, sizeof buf, "DROPPED_ROOT_UID_%d", run_uid);
        logline(getpid(), "gate", "start", "INFO", buf);
        fprintf(stderr, "gate: running as uid %d (root dropped after attach)\n", (int)getuid());
    }

    dispatch_context_t *ctp = dispatch_context_alloc(dpp);
    for (;;) {
        if ((ctp = dispatch_block(ctp)) == NULL) { perror("dispatch_block"); return 1; }
        dispatch_handler(ctp);
    }
}
