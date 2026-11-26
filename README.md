# vps — Debian desktop + RDP trên Railway

Image Debian bookworm chạy **XFCE + xrdp**, dùng được như một "VPS có màn hình".
Kèm `railway.toml` và hai đường kết nối:

1. **Railway TCP proxy** — cách mặc định, chắc chắn chạy trên mọi plan (kể cả Free).
2. **Tailscale overlay** — cách để có cảm giác "UDP / mượt hơn" dù Railway không public UDP.

---

## 1. Deploy

### Qua Dashboard
Tạo service mới từ repo này → Railway tự nhận `Dockerfile` (đã khai báo rõ trong `railway.toml`).

### Qua CLI
```bash
git clone <repo-của-bạn>.git vps && cd vps
railway init --name vps
railway up
```

### Biến môi trường quan trọng
Xem `env.example`. Tối thiểu nên đặt:

| Biến | Ý nghĩa |
|---|---|
| `RDP_USER` | Tên đăng nhập RDP (mặc định `user`) |
| `RDP_PASSWORD` | Mật khẩu RDP. **Để trống** → tự tạo random, in ở Deploy Logs |
| `ROOT_PASSWORD` | Tuỳ chọn, mật khẩu root |
| `RDP_PORT` | Cổng xrdp trong container, mặc định `3389` |
| `TS_ENABLE` | `true` để bật đường Tailscale |
| `TS_AUTHKEY` | Auth key Tailscale (dùng khi `TS_ENABLE=true`) |
| `TS_HOSTNAME` | Tên máy trên tailnet |

> Không commit mật khẩu vào git — đặt trong Railway → Variables.

### Kết nối qua TCP proxy (mặc định)
Service → **Settings → Networking → TCP Proxy → Add port** → điền `3389`.
Railway sẽ cho một địa dạng `xxx.proxy.rlwy.net:<port>`. Dùng địa chỉ đó trong
Windows Remote Desktop / macOS Windows App / FreeRDP:

```bash
xfreerdp /v:xxx.proxy.rlwy.net:15140 /u:user /p:<password> \
         /size:1440x900 /bpp:32 /gfx /clipboard
```

---

## 2. Về UDP trên Railway (đọc kỹ để không tốn công vô ích)

**Railway public networking KHÔNG hỗ trợ UDP — ở bất kỳ plan nào, kể cả trả phí.**
- Public: HTTP/HTTPS + **TCP Proxy** (TCP thuần).
- Private (`*.railway.internal`): **có UDP**, nhưng chỉ giữa các service trong cùng project/environment, không ra internet.
- Container Railway **không có `/dev/net/tun`**, nên không chạy WireGuard kiểu kernel được.

Thêm nữa: **xrdp không listen UDP 3389** (RDP UDP transport không được xrdp hỗ trợ).
Nên "bật UDP cho RDP" bằng sửa `xrdp.ini` là không có tác dụng.

👉 Kết luận: không thể có UDP public trực tiếp cho RDP trên Railway free.

---

## 3. Cách lấy đường truyền "UDP-like" trên Free: Tailscale userspace

Ý tưởng: bọc toàn bộ phiên RDP (TCP) trong **WireGuard của Tailscale**.
Tailscale chọn **UDP peer-to-peer trực tiếp** khi có thể, và tự động **fallback sang relay TCP/443 (DERP)**
khi NAT chặn UDP. Vì mọi kết nối được **khởi tạo từ trong container ra ngoài**, nó chạy được
dù Railway chặn UDP inbound. Đây là cách thực tế nhất để mượt hơn trên free.

### Thiết lập (1 lần)
1. Đăng nhập https://login.tailscale.com/admin/settings/keys
2. Tạo **reusable auth key** (không tick "single-use"; có thể tick "ephemeral" nếu không cần giữ máy).
3. Trong Railway → Variables của service, đặt:
   ```
   TS_ENABLE=true
   TS_AUTHKEY=tskey-auth-...
   TS_HOSTNAME=railway-vps
   RDP_PASSWORD=<mật khẩu mạnh>
   ```
4. Redeploy. Trong Deploy Logs sẽ hiện `tailscale status` kèm địa chỉ tailnet.

### Kết nối
Cài Tailscale trên máy cá nhân (free plan là đủ), đăng nhập cùng tailnet, rồi:

```
<TS_HOSTNAME>.<tên-tailnet>.ts.net:3389
```

Ví dụ: `railway-vps.tail12345.ts.net:3389` → điền vào RDP client, user/password như đã đặt.

Entrypoint dùng:
```sh
tailscaled --tun=userspace-networking ...     # không cần /dev/net/tun
tailscale serve --bg --tcp=3389 tcp://127.0.0.1:3389
```

### Mẹo giữ kết nối ổn định
- Tailscale mặc định **hết hạn key sau 180 ngày** → vào admin console tắt "Key expiry" cho máy này.
- Muốn giữ định danh máy qua mỗi redeploy: thêm **Volume** mount tại `/var/lib/tailscale`
  (state được lưu ở `tailscaled.state`). Nếu dùng auth key ephemeral thì không cần.
- Kiểm tra peer có đi thẳng (UDP) không: `tailscale ping <peer-ip>` trong service shell.
  Nếu hiện `via ...` relay → đang fallback TCP, vẫn dùng được nhưng chậm hơn.
- Nếu `tailscale serve` lỗi, TCP proxy của Railway vẫn hoạt động bình thường (hai đường độc lập).

---

## 4. Tuning để mượt hơn (áp dụng cho cả 2 đường)

- Client: tắt wallpaper, font smoothing, menu animation; bật **Persistent bitmap caching**.
- Dùng `/bpp:32 /gfx /gfx-h264:avc420` với FreeRDP nếu client hỗ trợ.
- Giữ độ phân giải vừa phải (1366x768 / 1440x900) — càng lớn càng tốn băng thông.
- Chọn **Region gần nhất** trong Railway Settings để giảm latency.
- `xrdp.ini` đã bật sẵn `use_fastpath=both`, `bulk_compression=true`, `max_bpp=32`.
- Muốn nhẹ hơn nữa: build với `--build-arg INSTALL_BROWSER=0` để bỏ Chromium.

---

## 5. Lưu ý bảo mật

- TCP proxy là public: **luôn đặt mật khẩu mạnh**. Nên giới hạn bằng Tailscale và **tắt TCP proxy** nếu dùng Tailscale.
- Không để `RDP_PASSWORD` trống trên service public (log sẽ lộ mật khẩu random).
- `railway.toml` dùng Config as Code — Railway đã thông báo tính năng này bị deprecate,
  ngưng hỗ trợ **2026-12-01**. Nếu sau đó config không còn được áp dụng, chuyển sang
  `.railway/railway.ts` (Infrastructure as Code) hoặc set builder/start command trong Dashboard.
  Dockerfile vẫn là nguồn build chính, nên service vẫn chạy bình thường.
