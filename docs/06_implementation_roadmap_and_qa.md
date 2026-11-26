# 06. Lộ trình Triển khai, Kiểm thử & Quản trị Rủi ro

## 1. Lộ trình xây dựng (4 Giai đoạn tăng tiến)

### Giai đoạn 1: Core Math & Audio Prototype (MVP lõi)
* **Mục tiêu:** Chứng minh thuật toán đồng bộ thời gian và chất lượng âm thanh ở tốc độ cao.
* **Đầu việc:**
  1. Cài đặt môi trường Python, FFmpeg, FluidSynth và 1 bộ SoundFont piano.
  2. Xây dựng `piano_geo.py` nạp `specs/piano_88_geometry.json`.
  3. Xây dựng `timeline/curve.py` (hàm $y(t)$ và nghịch đảo $t(y)$).
  4. Viết `rle_scanner.py` + `midi_writer.py` + `synth.py` test với 1 ảnh dải băng giả lập 88×500 px chạy 7 chặng Ping-Pong.
* **Tiêu chí hoàn thành:** Xuất ra `mastered.wav` không bị rè/clip ở pha `17x`, cao độ không bị méo khi tăng tốc.

### Giai đoạn 2: GPU Visualizer & FFmpeg Pipe
* **Mục tiêu:** Tạo ra video đầu tiên giống hệt phong cách tham chiếu.
* **Đầu việc:**
  1. Dựng ModernGL standalone context + nạp 2 Fragment Shader blueprint.
  2. Xây dựng cơ chế `u_x_to_col_lut` khớp chính xác 88 cột lên bàn phím thật.
  3. Xây dựng vòng lặp xuất frame pipe raw RGB24 vào FFmpeg ghép với `mastered.wav`.
* **Tiêu chí hoàn thành:** Video 1080p60 mượt, phím đàn sáng trùng khớp màu pixel và trùng khớp thời điểm phát tiếng.

### Giai đoạn 3: Strip Builder & Multi-Genre Engine
* **Mục tiêu:** Biến prototype thành tool sản xuất đa thể loại bằng file JSON.
* **Đầu việc:**
  1. Xây dựng `strip/builder.py` hỗ trợ đủ 4 loại layer (`sprite`, `pixel_text`, `hd_image`, `solid_bar`) và cờ `audible`.
  2. Thêm `Auto-Pixelizer`, `Scale Quantizer`, và chế độ `external_midi_sync`.
  3. Hoàn thiện CLI (`validate`, `preview-strip`, `render`, `init-from-folder`).
* **Tiêu chí hoàn thành:** Render thành công ít nhất 2 preset khác nhau hoàn toàn (`Money 16:9` và `VS Shorts 9:16`) mà không cần sửa code.

### Giai đoạn 4: Đóng gói UI & Tối ưu sản xuất hàng loạt
* **Mục tiêu:** Dễ thao tác hằng ngày, tăng tốc render.
* **Đầu việc:**
  1. Thêm hỗ trợ Texture Tiling cho dải băng siêu dài (`> 16384 px`).
  2. Bổ sung tùy chọn `h264_nvenc` (tự động fallback về `libx264` nếu máy không có GPU NVIDIA).
  3. Dựng Local Web UI bằng Gradio và tính năng Batch Queue.

## 2. Checklist Kiểm thử chất lượng (QA & AV-Sync Verification)

| Hạng mục kiểm thử | Phương pháp kiểm tra | Tiêu chuẩn đạt |
| :--- | :--- | :--- |
| **Đồng bộ hình–tiếng (A/V Sync)** | Tạo dải băng test chỉ có 1 vạch ngang trắng 1px ở 3 mốc (`00:05`, `01:00`, `02:00`). Mở video trong phần mềm dựng phim xem dạng sóng âm thanh (waveform). | Đỉnh sóng âm thanh trùng khớp trong phạm vi $\pm 1$ frame ($\pm 16.7	ext{ ms}$ ở 60fps) với khung hình vạch chạm đàn. |
| **Căn chỉnh 88 phím** | Tạo dải băng test vẽ 88 đường kẻ dọc màu xen kẽ tại cột `0, 1, 2... 87`. | Mỗi đường dọc chạy thẳng vào đúng tâm phím trắng/đen tương ứng từ `A0` đến `C8`, không lệch biên. |
| **Cách ly `AudioMask`** | Tạo 1 hàng gồm cột trái `audible: true`, cột giữa `audible: false`. | Video hiển thị đủ cả 2 cột; chỉ phím cột trái sáng và chỉ có nốt MIDI ở dải cột trái. |
| **Chống vỡ tiếng (Clipping)** | Đo mức đỉnh True Peak của `mastered.wav` bằng `ffmpeg -af ebur128`. | True Peak $\le -1.0	ext{ dBTP}$, Integrated Loudness quanh $-14	ext{ LUFS} \pm 1.5	ext{ LU}$. |
| **Dò rỉ tài nguyên** | Chạy `prstudio batch` liên tiếp 5 cấu hình. | Tiến trình FFmpeg & ModernGL context được giải phóng sạch (`ctx.release()`), RAM không tăng tích lũy. |

## 3. Ngoại lệ, Rủi ro kỹ thuật & Biện pháp phòng ngừa

1. **Rủi ro lệch cảm nhận hình ảnh ở ảnh HD không lượng tử hóa:**
   * *Vấn đề:* Ảnh HD có chi tiết dày đặc và nền phức tạp khiến thuật toán Pixel-to-MIDI phát ra tiếng ồn trắng liên tục.
   * *Giải pháp:* Bắt buộc dùng `audio.mode = "scale_quantized_midi"` kèm ngưỡng mật độ hoặc chuyển sang `external_midi_sync` cho các video dùng ảnh HD.
2. **Rủi ro thiếu phím đen / sai tỷ lệ khi xem trên màn hình điện thoại (`9:16`):**
   * *Vấn đề:* Ở khung hình dọc rộng `1080px`, mỗi phím trắng chỉ rộng khoảng `20.7 px` và phím đen rộng khoảng `12.4 px`. Nếu thêm quá nhiều chữ nhỏ ở 3 cột sẽ khó đọc.
   * *Giải pháp:* Với định dạng `9:16`, ưu tiên layout `1-column` hoặc `2-column` và tăng `row_height` lên gấp `1.5x`–`2x` so với `16:9`.
3. **Rủi ro lỗi biến thể codec NVIDIA NVENC:**
   * *Vấn đề:* `h264_nvenc` không dùng tham số `-crf` như `libx264`, mà dùng `-rc vbr -cq <val>`. Nếu truyền nhầm tham số, FFmpeg sẽ báo lỗi hoặc xuất bitrate thấp bất thường.
   * *Giải pháp:* Viết hàm ánh xạ tham số encoder riêng trong `muxer.py` cho từng codec (`libx264`, `h264_nvenc`, `libx265`).
4. **Rủi ro bị thuật toán nền tảng gắn nhãn Nội dung lặp lại (Repetitious Content):**
   * *Vấn đề:* Nếu giữ nguyên nền đen tuyệt đối, cùng 1 SoundFont piano, cùng kịch bản 7 lượt Ping-Pong và chỉ đổi icon rồi đăng hàng loạt, kênh có nguy cơ bị hạn chế đề xuất hoặc bật kiếm tiền.
   * *Giải pháp:* Thay đổi tổ hợp SoundFont (Piano / Chiptune / Synth / Strings), thay đổi thang âm (`Scale Quantizer`), biến tấu cấu trúc nhịp độ (`timeline.segments`), bổ sung hiệu ứng ánh sáng/màu nền hoặc kết hợp nhịp nhạc thật (`external_midi_sync`) theo từng series nội dung.
