# HiRes Music (iOS • TrollStore Ready)

Ứng dụng nghe nhạc trực tuyến chất lượng cao (FLAC Lossless / 320 kbps) và phát nhạc Offline viết hoàn toàn bằng **SwiftUI + AVFoundation** (không cần thư viện bên thứ ba), tương thích iOS 15.0 trở lên và có sẵn **GitHub Actions** tự động build tệp `.ipa` để cài qua **TrollStore**.

## Tính năng chính

- **Tìm kiếm & Bảng xếp hạng chuẩn (không cần đăng nhập / không cần Apple Music)**:
  - **iTunes Search API & Top Charts**: Tìm chính xác mọi bài hát và ca sĩ **V-Pop, K-Pop, US-UK, J-Pop** với ảnh bìa 600x600 sắc nét, nghe thử AAC 30s và tự động hiển thị lời bài hát đầy đủ (LRCLIB).
  - **Radio Nhạc 24/7 theo thể loại**: Các đài nhạc **Nhạc Việt, K-Pop, US-UK Pop, EDM, Lo-Fi Chill** (đã lọc sạch các kênh không phải âm nhạc).
  - **Subsonic / OpenSubsonic / Navidrome**: Kết nối thư viện nhạc Lossless tự host của riêng bạn (tùy chọn tải bản gốc FLAC hoặc chuyển mã 320/192/128 kbps).
- **Tải nhạc & Nghe Offline**:
  - Chọn chất lượng trước khi tải (`FLAC Lossless`, `MP3 320k`, `192k`, `128k` tùy nguồn).
  - Tự động ưu tiên phát bản tải Offline khi có sẵn trên máy.
  - Nhập tệp nhạc & video trực tiếp từ ứng dụng **Tệp (Files)** (`FLAC`, `ALAC`, `WAV`, `MP3`, `M4A`, `MP4`, `MOV`, `.LRC`).
  - Tải từ đường dẫn tệp trực tiếp (`http`/`https`) của nguồn mở hoặc máy chủ cá nhân.
  - *Lưu ý*: Ứng dụng không tích hợp tính năng tải/rip từ YouTube hay các nền tảng có bảo vệ bản quyền.
- **Trình phát đầy đủ tính năng & Lời bài hát đồng bộ**:
  - Tự động tải lời đồng bộ (`.lrc`) qua **LRCLIB**, tự cuộn theo thời gian thực và **chạm vào dòng lời để tua**.
  - Hỗ trợ nhập/dán lời `.lrc` thủ công hoặc nạp tệp `.lrc` cục bộ.
  - Đầy đủ chế độ: **Lặp lại** (Tắt / Lặp toàn bộ / Lặp 1 bài), **Phát ngẫu nhiên (Shuffle)**, **Hàng đợi kéo thả**, **Tốc độ phát** (0.5x–2.0x), **Hẹn giờ tắt nhạc**, **Yêu thích**, **Playlist tùy chỉnh**.
  - Chạy nền mượt mà (`UIBackgroundModes: audio`), điều khiển ngoài Màn hình khóa / Control Center và nút **AirPlay**.

## Cách đưa lên GitHub và build file `.ipa` cho TrollStore

1. Tạo một repository mới trên GitHub (Public hoặc Private đều được).
2. Mở terminal tại thư mục mã nguồn này và push lên GitHub:
   ```bash
   git init
   git add .
   git commit -m "Initial commit: HiRes Music iOS app"
   git branch -M main
   git remote add origin https://github.com/<USERNAME>/<REPO_NAME>.git
   git push -u origin main
   ```
3. Vào tab **Actions** trên GitHub -> chọn workflow **Build iOS IPA (TrollStore)** đang chạy (hoặc bấm **Run workflow**).
4. Sau khi build xong (~2–3 phút), kéo xuống mục **Artifacts** -> tải tệp `HiResMusic-TrollStore-IPA.zip`, giải nén lấy `HiResMusic-TrollStore.ipa`.
5. Gửi file `HiResMusic-TrollStore.ipa` sang iPhone/iPad và mở bằng **TrollStore** để cài đặt.
