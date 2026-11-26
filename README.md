# vps — Debian desktop + RDP trên Railway

Image Debian bookworm chạy **XFCE + xrdp**, dùng như một "VPS có màn hình".
Kèm `railway.toml` để Railway build từ `Dockerfile`.

---

## 1. Deploy

### Dashboard
Tạo service mới từ repo này → Railway tự nhận `Dockerfile` (đã khai báo trong `railway.toml`).

### CLI
```bash
git clone <repo-của-bạn>.git vps && cd vps
railway init --name vps
railway up
```

### Biến môi trường
Xem `env.example`. Tối thiểu nên đặt:

| Biến | Ý nghĩa |
|---|---|
| `RDP_USER` | Tên đăng nhập RDP (mặc định `root`) |
| `RDP_PASSWORD` | Mật khẩu RDP (mặc định `root`). Để trống → tự tạo random, in ra Deploy Logs |
| `ROOT_PASSWORD` | Mật khẩu root (mặc định `root`) |
| `RDP_PORT` | Cổng xrdp trong container, mặc định `3389` |

> Đặt mật khẩu trong Railway → Variables, không commit vào git.

### Mở cổng ra internet (bắt buộc)
Service → **Settings → Networking → TCP Proxy → Add port** → điền `3389`.
Railway trả địa chỉ dạng `xxx.proxy.rlwy.net:<port>`.

Kết nối bằng Windows Remote Desktop, macOS Windows App, hoặc FreeRDP:

```bash
xfreerdp /v:xxx.proxy.rlwy.net:15140 /u:root /p:root \
         /size:1440x900 /bpp:32 /gfx /clipboard
```

---

## 2. Về UDP trên Railway (đọc kỹ)

**Không có UDP public trên Railway — kể cả plan trả phí.** Mình đã kiểm tra tài liệu chính thức:

- **Public networking**: chỉ HTTP/HTTPS + **TCP Proxy** (TCP thuần). Không có UDP proxy.
- **Private networking** (`*.railway.internal`): có UDP, nhưng **chỉ giữa các service trong cùng project/environment**, không ra internet.
- Container Railway **không có `/dev/net/tun`**, nên không chạy được WireGuard/kernel VPN.
- Thêm nữa: **xrdp không hỗ trợ listen UDP 3389**. RDP UDP transport không có trong xrdp.

👉 Vậy với xrdp + Railway, **không thể biến kết nối thành UDP**. Không có cờ hay cấu hình nào trong `xrdp.ini` làm được điều đó. Không nên tốn thời gian thử các "UDP tunnel" vì đầu kia vẫn là TCP và Railway không chuyển tiếp UDP public.

Nếu bắt buộc phải có UDP thật (ví dụ game server, VoIP), Railway không phải nền tảng phù hợp — cần VPS có IP public và mở UDP. Với riêng remote desktop, giải pháp thay thế không dùng RDP/xrdp là RustDesk (P2P UDP, có relay), nhưng đó là giao thức khác, không phải RDP.

---

## 3. Tuning để RDP qua TCP mượt hơn

Dù chỉ có TCP, vẫn cải thiện đáng kể:

- Trên client: tắt wallpaper, font smoothing, menu animation; bật **Persistent bitmap caching**.
- FreeRDP: dùng `/bpp:32 /gfx /gfx-h264:avc420` (nếu client hỗ trợ) và `/clipboard`.
- Giữ độ phân giải vừa phải (1366x768 hoặc 1440x900).
- Chọn **Region gần nhất** trong Railway Settings để giảm latency.
- Image đã bật sẵn trong `xrdp.ini`: `use_fastpath=both`, `bulk_compression=true`, `max_bpp=32`.
- Nhẹ hơn nữa: build với `--build-arg INSTALL_BROWSER=0` để bỏ Chromium.

---

## 4. Lưu ý

- Mặc định là `root/root` để tiện setup. Vì TCP proxy là public, **hãy đổi mật khẩu ngay** trong Railway Variables trước khi dùng thật (`RDP_PASSWORD`, `ROOT_PASSWORD`). Đừng để `RDP_PASSWORD` trống trên service public vì log sẽ in mật khẩu random.
- `railway.toml` dùng Config as Code, Railway đã deprecate tính năng này từ **2026-12-01**. Nếu sau đó config không còn áp dụng, set builder/start command trong Dashboard hoặc chuyển sang `.railway/railway.ts`. Dockerfile vẫn là nguồn build chính nên service vẫn chạy bình thường.
