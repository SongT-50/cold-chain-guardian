#!/bin/bash
# Restore a clean QSTI QEMU disk from the original archive, writing it sparsely (zero blocks skipped).
set -e
D=/root/qnxqemu/qemu/output
[ -f /root/qnxqemu/qemu.pid ] && kill $(cat /root/qnxqemu/qemu.pid) 2>/dev/null || true
sleep 2
cat /mnt/c/Users/samsung/qnx800/images/qemu/qnx_sdp8.0_qemu_quickstart_20260902.tar.gz.* \
  | tar -xzOf - qemu/output/disk-qemu \
  | dd of=$D/disk-qemu.new bs=1M conv=sparse status=none
mv -f $D/disk-qemu.new $D/disk-qemu
du -sh --apparent-size $D/disk-qemu; du -sh $D/disk-qemu; df -h / | tail -1
