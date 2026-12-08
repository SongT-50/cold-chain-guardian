#!/bin/bash
# Start QNX QSTI in QEMU (WSL, KVM) as a daemon; serial console -> /root/qnxqemu/serial.log; ssh on localhost:2222.
D=/root/qnxqemu/qemu
# graceful shutdown first (an abrupt kill during heavy disk writes corrupted the image once)
if [ -f /root/qnxqemu/qemu.pid ] && kill -0 $(cat /root/qnxqemu/qemu.pid) 2>/dev/null; then
  sshpass -p qnxuser ssh -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 qnxuser@localhost 'echo qnxuser | sudo -S sync; echo qnxuser | sudo -S shutdown' >/dev/null 2>&1 || true
  for i in $(seq 1 20); do kill -0 $(cat /root/qnxqemu/qemu.pid) 2>/dev/null || break; sleep 1; done
  kill $(cat /root/qnxqemu/qemu.pid) 2>/dev/null
fi
sleep 1
[ -f $D/output/disk-qemu.vmdk.orig ] && cp $D/output/disk-qemu.vmdk.orig $D/output/disk-qemu.vmdk   # QEMU rewrites the descriptor; an abrupt kill once left it broken
cd $D && qemu-system-x86_64 -enable-kvm -cpu host,host-phys-bits-limit=39 -smp 4 -m 4G \
  -drive file=$D/output/disk-qemu.vmdk,if=ide,id=drv0 -kernel $D/output/ifs.bin \
  -netdev user,id=net0,hostfwd=tcp::2222-:22,hostfwd=tcp::8080-:8080 -device virtio-net-pci,netdev=net0 \
  -object rng-random,filename=/dev/urandom,id=rng0 -device virtio-rng-pci,rng=rng0 \
  -vga none -display none -serial file:/root/qnxqemu/serial.log -monitor none \
  -pidfile /root/qnxqemu/qemu.pid -daemonize
for i in $(seq 1 90); do grep -q "login:" /root/qnxqemu/serial.log 2>/dev/null && { echo "BOOTED after ${i}x2s"; exit 0; }; sleep 2; done
echo "BOOT_TIMEOUT"; tail -20 /root/qnxqemu/serial.log; exit 1
