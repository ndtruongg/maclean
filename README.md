# Maclean

**Smart macOS Cleaner** — Ứng dụng native macOS (Swift + SwiftUI) giúp quản lý toàn diện dung lượng ổ đĩa, ứng dụng đã cài, cache hệ thống và rác lập trình viên một cách an toàn.

## Tính năng chính
- **Dashboard & Smart Scan**: Biểu đồ dung lượng đồng bộ chuẩn macOS System Settings, quét tổng hợp 1 chạm và lịch sử giải phóng dung lượng.
- **System Junk**: Dọn User App Caches, Logs & Crash Reports, Browser Caches, Trash, bộ cài đặt bỏ quên (`.dmg`/`.pkg`), và kiểm tra iOS Backups.
- **Dev & Tool Cleaner (3 tầng toàn diện)**:
  - **Universal Tool Caches**: Quét toàn bộ `~/.cache/*` và dev caches trong `~/Library/Caches`.
  - **Hidden Tool Folders (`~/.*`)**: Tự động phát hiện mọi thư mục ẩn dung lượng lớn của công cụ/SDK.
  - **Project Build Artifacts**: Tự động tìm `node_modules`, `target`, `.venv`, `build`, `dist`, `.next`, `Pods`, `.dart_tool`, `.gradle`... trong các thư mục dự án.
  - **Smart Handlers**: Xcode (`DerivedData`, `CoreSimulator`, `DeviceSupport`, `Archives`) & Docker reclaimable cache.
- **Space Lens**: Bản đồ dung lượng 100% thư mục trên máy (kể cả thư mục ẩn), hỗ trợ đi sâu vào từng thư mục và xem trước Quick Look.
- **App Manager & Deep Uninstaller**: Thống kê dung lượng thực tế của ứng dụng (`.app` + toàn bộ file liên kết trong `~/Library`), lọc app lâu chưa mở qua Spotlight và gỡ sạch an toàn.
- **Large & Unused Files**: Lọc file cá nhân dung lượng lớn & lâu chưa mở, xem trước trực tiếp bằng Quick Look.
- **An toàn (SafetyGuard)**: Mặc định chuyển vào **Trash** (khôi phục được), bảo vệ cứng các vùng hệ thống & credentials (`/System`, `~/.ssh`, Keychains...).

---

## Cài đặt cho người dùng (Từ file `.dmg`)

1. Tải file `Maclean-<version>.dmg` mới nhất từ mục **Releases**.
2. Mở file `.dmg` và kéo **Maclean.app** thả vào thư mục **Applications**.
3. **Lưu ý lần mở đầu tiên (macOS Gatekeeper)**:
   Vì Maclean là ứng dụng miễn phí chưa ký chứng chỉ Apple Developer trả phí, macOS có thể cảnh báo khi mở lần đầu. Bạn có thể mở bằng 1 trong 2 cách:
   - Mở **System Settings → Privacy & Security**, kéo xuống dưới và bấm **Open Anyway** ở mục Maclean.
   - Hoặc chạy 1 lệnh sau trong Terminal:
     ```bash
     xattr -cr /Applications/Maclean.app
     ```
4. Để Maclean quét đầy đủ `~/Library` và Thùng rác, cấp quyền **Full Disk Access** trong *System Settings → Privacy & Security → Full Disk Access*.

---

## Dành cho nhà phát triển (Build & Đóng gói phát hành)

### Build nhanh để chạy thử trên máy
```bash
./scripts/build_app.sh
open build/Maclean.app
```

### Đóng gói bản phát hành Universal `.dmg` (Apple Silicon + Intel)
```bash
./scripts/package_dmg.sh 1.0.0
```
Kết quả sẽ tạo ra trong thư mục `build/`:
- `build/Maclean-1.0.0.dmg` (chứa `Maclean.app` bản Universal + shortcut `Applications`)
- `build/Maclean-1.0.0.dmg.sha256` (mã kiểm tra toàn vẹn SHA-256)

Chỉ cần tạo một **GitHub Release** mới (tag `v1.0.0`) và tải 2 file trên lên là mọi người có thể tải về cài đặt ngay.
