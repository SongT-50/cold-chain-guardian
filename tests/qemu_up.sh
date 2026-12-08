#!/bin/bash
# Start QNX QSTI in QEMU (WSL, KVM) as a daemon; serial console -> /root/qnxqemu/serial.log; ssh on localhost:2222.
D=/root/qnxqemu/qemu
[ -f /root/qnxqemu/qemu.pid ] && kill $(cat /root/qnxqemu/qemu.pid) 2>/dev/null; sleep 1
cd $D && qemu-system-x86_64 -enable-kvm -cpu host,host-phys-bits-limit=39 -smp 4 -m 4G \
  -drive file=$D/output/disk-qemu.vmdk,if=ide,id=drv0 -kernel $D/output/ifs.bin \
  -netdev user,id=net0,hostfwd=tcp::2222-:22,hostfwd=tcp::8080-:8080 -device virtio-net-pci,netdev=net0 \
  -object rng-random,filename=/dev/urandom,id=rng0 -device virtio-rng-pci,rng=rng0 \
  -vga none -display none -serial file:/root/qnxqemu/serial.log -monitor none \
  -pidfile /root/qnxqemu/qemu.pid -daemonize
for i in $(seq 1 90); do grep -q "login:" /root/qnxqemu/serial.log 2>/dev/null && { echo "BOOTED after ${i}x2s"; exit 0; }; sleep 2; done
echo "BOOT_TIMEOUT"; tail -20 /root/qnxqemu/serial.log; exit 1
