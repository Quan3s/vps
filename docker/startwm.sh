#!/bin/sh
# Được xrdp/sesman gọi khi một phiên RDP mới mở ra.
if [ -r /etc/profile ]; then
    . /etc/profile
fi

# Tránh xung đột bus kế thừa từ tiến trình cha
unset DBUS_SESSION_BUS_ADDRESS
unset XDG_RUNTIME_DIR

exec dbus-launch --exit-with-session startxfce4
