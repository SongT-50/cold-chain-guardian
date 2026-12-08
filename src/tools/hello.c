/* hello.c - first cross-compiled program for QNX 8.0 (sanity check of the toolchain). */
#include <stdio.h>
#include <sys/neutrino.h>
#include <process.h>

int main(void) {
    printf("Hello QNX from Cold-Chain Guardian (pid %d, node-local channel test)\n", getpid());
    int chid = ChannelCreate(0);           /* QNX-native: create a message-passing channel */
    printf("ChannelCreate -> chid=%d\n", chid);
    if (chid != -1) ChannelDestroy(chid);
    return 0;
}
