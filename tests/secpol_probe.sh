#!/bin/sh
ls /proc/boot | grep -i -E "secpol|secpolpush|secpolgenerate|secpolcompile"
ls -la /etc/secpol* /proc/boot/secpol* /data/var/secpol* 2>&1 | head
which secpolpush secpolcompile secpollaunch on 2>&1
pidin -f an | grep -i secpol
pidin ar | head -3
id
ls -la /dev/secpol* 2>&1 | head -3
grep -rl -i secpol /proc/boot/*.sh /etc/*.sh /proc/boot/*.xml 2>/dev/null | head
