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
    sed -i -E "s/^port=.*/port=${RDP_PORT}/" /etc/xrdp/xrdp.ini
fi

mkdir -p /run/xrdp /var/log/xrdp /home/"$RDP_USER"/.config
chown -R "$RDP_USER":"$RDP_USER" /home/"$RDP_USER"

# --- System bus ---
mkdir -p /run/dbus
dbus-daemon --system --fork 2>/dev/null || true

# --- xrdp ---
echo "Starting xrdp on port $RDP_PORT ..."
/usr/sbin/xrdp-sesman
/usr/sbin/xrdp

# --- Tailscale: lớp phủ WireGuard (UDP khi có thể, fallback TCP/DERP) ---
if [ "${TS_ENABLE:-false}" = "true" ]; then
    if [ -z "${TS_AUTHKEY:-}" ]; then
        echo "TS_ENABLE=true nhưng TS_AUTHKEY trống -> bỏ qua Tailscale."
    else
        echo "Starting tailscaled (userspace networking, không cần /dev/net/tun) ..."
        mkdir -p /var/lib/tailscale /run/tailscale
        /usr/sbin/tailscaled \
            --tun=userspace-networking \
            --state=/var/lib/tailscale/tailscaled.state \
            --socket=/run/tailscale/tailscaled.sock \
            --socks5-server=127.0.0.1:1055 \
            --outbound-http-proxy-listen=127.0.0.1:1056 \
            >/var/log/tailscaled.log 2>&1 &

        i=0
        while [ ! -S /run/tailscale/tailscaled.sock ] && [ "$i" -lt 30 ]; do
            sleep 1
            i=$((i + 1))
        done

        if [ -S /run/tailscale/tailscaled.sock ]; then
            TS="/usr/bin/tailscale --socket=/run/tailscale/tailscaled.sock"
            $TS up --authkey="$TS_AUTHKEY" \
                   --hostname="${TS_HOSTNAME:-railway-vps}" \
                   --accept-dns=false \
                || echo "tailscale up thất bại, xem /var/log/tailscaled.log"
            $TS serve --bg --tcp="$RDP_PORT" "tcp://127.0.0.1:$RDP_PORT" \
                || echo "tailscale serve thất bại; vẫn dùng được Railway TCP proxy."
            echo "Tailscale status:"
            $TS status || true
        else
            echo "Không thấy socket tailscaled; xem /var/log/tailscaled.log"
        fi
    fi
fi

echo "RDP sẵn sàng. Đăng nhập với user '$RDP_USER' và mật khẩu đã đặt."
exec tail -f /dev/null
