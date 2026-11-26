# Debian + XFCE + xrdp, chạy được trên Railway (TCP proxy hoặc Tailscale overlay)
FROM debian:bookworm-slim

LABEL org.opencontainers.image.description="Debian desktop with xrdp/RDP for Railway"

ENV DEBIAN_FRONTEND=noninteractive \
    TZ=Etc/UTC \
    LANG=en_US.UTF-8 \
    RDP_USER=user \
    RDP_PASSWORD="" \
    ROOT_PASSWORD="" \
    RDP_PORT=3389 \
    TS_ENABLE=false \
    TS_AUTHKEY="" \
    TS_HOSTNAME=railway-vps

# Đặt 0 nếu không muốn cài Chromium (giảm dung lượng image)
ARG INSTALL_BROWSER=1

# 1) Apt + repo chính thức của Tailscale
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates curl gnupg; \
    install -d -m 0755 /etc/apt/keyrings; \
    curl -fsSL https://pkgs.tailscale.com/stable/debian/bookworm.noarmor.gpg \
        -o /etc/apt/keyrings/tailscale-archive-keyring.gpg; \
    curl -fsSL https://pkgs.tailscale.com/stable/debian/bookworm-tailscale.list \
        -o /etc/apt/sources.list.d/tailscale.list; \
    apt-get update

# 2) Desktop + xrdp + Tailscale
RUN set -eux; \
    apt-get install -y --no-install-recommends \
        xfce4 \
        xfce4-terminal \
        xrdp \
        xorgxrdp \
        xserver-xorg-legacy \
        dbus-x11 \
        xauth \
        x11-xserver-utils \
        xdg-utils \
        fonts-dejavu-core \
        locales \
        procps \
        net-tools \
        iproute2 \
        sudo \
        nano \
        tailscale; \
    if [ "$INSTALL_BROWSER" = "1" ]; then \
        apt-get install -y --no-install-recommends chromium; \
    fi; \
    apt-get clean; \
    rm -rf /var/lib/apt/lists/*

# 3) Locale, X wrapper và vài tinh chỉnh xrdp để mượt hơn
RUN set -eux; \
    sed -i 's/^# *en_US.UTF-8/en_US.UTF-8/' /etc/locale.gen; \
    locale-gen; \
    echo "allowed_users=anybody" > /etc/X11/Xwrapper.config; \
    sed -i -E 's/^[;#]?port=.*/port=3389/'      /etc/xrdp/xrdp.ini; \
    sed -i -E 's/^[;#]?address=.*/address=0.0.0.0/' /etc/xrdp/xrdp.ini; \
    sed -i -E 's/^[;#]?max_bpp=.*/max_bpp=32/'  /etc/xrdp/xrdp.ini; \
    sed -i -E 's/^[;#]?use_fastpath=.*/use_fastpath=both/' /etc/xrdp/xrdp.ini; \
    sed -i -E 's/^[;#]?bulk_compression=.*/bulk_compression=true/' /etc/xrdp/xrdp.ini; \
    sed -i -E 's|^[#;]?LogFile=.*|LogFile=/dev/stdout|' /etc/xrdp/xrdp.ini; \
    sed -i -E 's|^[#;]?LogFile=.*|LogFile=/dev/stdout|' /etc/xrdp/sesman.ini; \
    mkdir -p /run/xrdp /var/log/xrdp /var/lib/tailscale /run/tailscale

COPY docker/startwm.sh /etc/xrdp/startwm.sh
COPY docker/entrypoint.sh /entrypoint.sh

RUN chmod 0755 /etc/xrdp/startwm.sh /entrypoint.sh

EXPOSE 3389

ENTRYPOINT ["/entrypoint.sh"]
