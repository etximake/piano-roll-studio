# 04. Module 3 & 4: GPU Perspective Renderer & FFmpeg Muxer

Module 3 tận dụng GPU thông qua **ModernGL** ở chế độ không cần cửa sổ hiển thị (headless standalone context) để vẽ hàng nghìn khung hình với tốc độ cao, sau đó truyền trực tiếp dữ liệu thô sang Module 4 (FFmpeg).

## 1. Tại sao dùng Single-Quad Fragment Shader thay vì vẽ từng hình khối?

Nếu tạo riêng lẻ từng đối tượng 2D/3D cho mỗi pixel (ví dụ 88 cột × 150 hàng hiển thị = 13.200 hình chữ nhật mỗi khung hình), chi phí cập nhật CPU/GPU tăng rất nhanh.

Thay vào đó, toàn bộ vùng **Highway 3D** chỉ là **1 hình chữ nhật duy nhất (2 tam giác)** phủ phần trên bàn phím:
* Toàn bộ dải băng `VisualBuffer` được tải lên GPU **một lần duy nhất** dưới dạng `Texture2D` (nếu chiều cao dải băng vượt giới hạn `GL_MAX_TEXTURE_SIZE` của GPU, thường là `16384` px, hệ thống tự động chia thành các lát texture nối tiếp hoặc dùng `Texture2DArray` — xem mục Xử lý dải băng siêu dài bên dưới).
* Ở mỗi khung hình $f \in [0, N-1]$:
  1. Tính $t = f / 	ext{fps}$ và $y = Y(t)$.
  2. Cập nhật uniform `u_scroll_row = y`.
  3. Cập nhật texture `u_key_state_tex` (chỉ đúng `88 × 4 = 352 bytes` mỗi frame!) chứa trạng thái sáng và màu RGB của 88 phím đang chạm tại hàng `int(round(y))`.
  4. Gọi 2 lệnh `vao.render()` (1 cho Highway, 1 cho Keyboard Overlay).

## 2. Xử lý dải băng siêu dài (Large Strip Tiling)

**[Nhận định có căn cứ]** Các GPU phổ thông giới hạn chiều cao tối đa của một `Texture2D` ở mức `16384` hoặc `32768` pixel. Với video dài hoặc dùng chế độ HD (`row_height = 64px` × 500 items = `32000px`), nạp 1 texture duy nhất sẽ gây lỗi OpenGL.

**Thiết kế chống tràn Texture (Sliding Window Texture):**
* Thay vì nạp toàn bộ dải băng dài vô hạn vào GPU, chỉ tạo một `Texture2D` cửa sổ trượt có chiều cao cố định (ví dụ `1024` hàng, lớn hơn `visible_rows_ahead` tối thiểu 2 lần).
* Hoặc chia dải băng thành các trang `page_size = 4096` hàng trong một `Texture2DArray(W, 4096, num_pages)`. Shader tính `page = int(target_row) / 4096` và `local_row = mod(target_row, 4096)` để lấy mẫu liền mạch mà không giới hạn độ dài video.

## 3. Tính toán trạng thái sáng bàn phím (`key_state[88]`)

Tại mỗi khung hình $f$ với vị trí hiện tại $y = Y(t)$:
* Lấy hàng tương ứng `row_idx = clamp(int(floor(y)), 0, H_strip - 1)`.
* Với từng phím `k` trong `0..87`:
  * Kiểm tra điều kiện kích hoạt:
    * Nếu `require_audible_for_highlight == True`: phím sáng khi và chỉ khi `AudioMask[row_idx, k].audible == True`.
    * Nếu `require_audible_for_highlight == False`: phím sáng khi pixel tại `(row_idx, k)` có `alpha >= alpha_threshold`.
  * Nếu phím sáng, gán màu theo `color_match_mode`:
    * `exact_pixel_rgb`: lấy chính xác màu RGB từ `AudioMask.key_rgb[row_idx, k]`.
    * `fixed_accent_color`: lấy màu chủ đạo cố định theo cấu hình.
    * `rainbow_by_pitch`: chuyển đổi `k / 87.0` qua không gian màu HSV $	o$ RGB.
* **Chống nhấp nháy ở tốc độ cao (High-Speed Persistence):**
  * Ở pha `15x–20x`, giữa 2 khung hình liên tiếp cách nhau $1/60$ giây, đầu đọc $y$ có thể nhảy qua `5–15` hàng pixel cùng lúc.
  * Nếu chỉ đọc đúng 1 hàng `y(t)`, một số item mỏng có thể bị "nhảy cóc" không làm sáng phím.
  * **Giải pháp:** Quét hợp nhất (OR-blend / lấy pixel sáng mới nhất) trong dải hàng từ `y(t_prev)` đến `y(t_curr)` để đảm bảo mọi vật thể lướt qua bàn phím đều để lại tín hiệu sáng phím mượt mà.

## 4. Dựng bàn phím 88 phím & Tích hợp Hiệu ứng mở rộng

* **Phím đàn 2D sắc nét:** Vẽ bằng Fragment Shader `keyboard_overlay.frag.glsl` dựa trên `piano_88_geometry.json`, tự động tương thích mọi độ phân giải (`1080p`, `4K`, `1080x1920`) mà không bị vỡ nét ảnh bitmap.
* **Tùy chọn Post-Processing (Multi-pass FBO):**
  * Nếu `bloom_intensity > 0`: render cảnh ra FBO trung gian, trích xuất vùng sáng, áp dụng 2 bước Gaussian Blur (ngang + dọc) rồi cộng gộp (additive blend) vào khung hình cuối.
  * Hỗ trợ chuyển đổi mượt giữa `16:9` (Desktop YouTube) và `9:16` (YouTube Shorts/TikTok) chỉ bằng cách thay đổi kích thước viewport FBO và thông số `fov_deg` / `visible_rows_ahead`.

## 5. Pipe trực tiếp vào FFmpeg (Module 4)

Lưu ý quan trọng về hệ tọa độ OpenGL: gốc `(0, 0)` của OpenGL nằm ở **góc dưới bên trái**, trong khi FFmpeg đọc ảnh từ **góc trên bên trái**. Cần lật trục dọc trong Shader (hoặc dùng filter `-vf vflip` của FFmpeg).

```python
ffmpeg_cmd = [
    "ffmpeg", "-y",
    "-f", "rawvideo",
    "-vcodec", "rawvideo",
    "-pix_fmt", "rgb24",
    "-s", f"{width}x{height}",
    "-r", str(fps),
    "-i", "-",                    # Đọc luồng RGB24 từ stdin
    "-i", "temp/mastered.wav",    # Đọc âm thanh đã mastering
    "-vf", "vflip",               # Lật ngược trục Y của OpenGL
    "-c:v", codec,                # libx264 hoặc h264_nvenc
    "-crf", str(crf),             # (Nếu dùng nvenc thì đổi sang -cq)
    "-pix_fmt", "yuv420p",
    "-c:a", "aac",
    "-b:a", "256k",
    "-shortest",
    output_path
]
```

* Khi kết thúc vòng lặp frame: đóng `proc.stdin`, gọi `proc.wait()`, kiểm tra `returncode == 0` để chắc chắn file MP4 đã đóng gói `moov atom` hoàn chỉnh.
