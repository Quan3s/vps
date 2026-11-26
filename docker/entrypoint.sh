#!/bin/sh
set -eu

RDP_USER="${RDP_USER:-user}"
RDP_PORT="${RDP_PORT:-3389}"

# --- Tài khoản & mật khẩu RDP ---
if [ -z "${RDP_PASSWORD:-}" ]; then
    RDP_PASSWORD="$(tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 16)"
    echo "============================================================"
    echo " RDP_PASSWORD chưa đặt -> đã tạo mật khẩu ngẫu nhiên:"
    echo "   user: $RDP_USER"
    echo "   pass: $RDP_PASSWORD"
    echo " Đặt RDP_PASSWORD trong Railway Variables để dùng mật khẩu riêng."
    echo "============================================================"
fi

if ! id -u "$RDP_USER" >/dev/null 2>&1; then
    useradd -m -s /bin/bash "$RDP_USER"
fi
echo "$RDP_USER:$RDP_PASSWORD" | chpasswd
usermod -aG sudo "$RDP_USER" 2>/dev/null || true

if [ -n "${ROOT_PASSWORD:-}" ]; then
    echo "root:$ROOT_PASSWORD" | chpasswd
fi

# --- Đổi cổng RDP nếu cần ---
if [ "$RDP_PORT" != "3389" ]; then
    sed -i -E "1,/^\[Logging\]/{s/^port=.*/port=${RDP_PORT}/}" /etc/xrdp/xrdp.ini
fi

mkdir -p /run/xrdp /var/log/xrdp
if [ "$RDP_USER" != "root" ]; then
    mkdir -p "/home/$RDP_USER/.config"
    chown -R "$RDP_USER":"$RDP_USER" "/home/$RDP_USER"
fi

# --- System bus ---
mkdir -p /run/dbus
dbus-daemon --system --fork 2>/dev/null || true

# --- xrdp ---
echo "Starting xrdp on port $RDP_PORT ..."
/usr/sbin/xrdp-sesman
/usr/sbin/xrdp

echo "RDP sẵn sàng. Đăng nhập với user '$RDP_USER' và mật khẩu đã đặt."
exec tail -f /dev/null
