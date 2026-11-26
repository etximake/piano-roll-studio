# 05. Đặc tả Giao diện CLI & Web UI nội bộ

Hệ thống thiết kế ưu tiên **CLI-first** (phục vụ tự động hóa, render hàng loạt, dễ gọi từ script hoặc AI Agent), sau đó bọc thêm một lớp **Local Web UI** mỏng phía trên gọi trực tiếp các hàm lõi.

## 1. Giao diện dòng lệnh (CLI Specification)

Sử dụng `Typer` + `Rich` (hiển thị thanh tiến trình, ước lượng thời gian, cảnh báo rõ ràng).

### Các lệnh chính

1. **Kiểm định cấu hình & tài nguyên trước khi render:**
   ```bash
   prstudio validate configs/money_rollercoaster.json
   ```
   * Kiểm tra JSON Schema, tồn tại của các file ảnh/font/SoundFont, kiểm tra tràn cột `col_start..col_end`, và kiểm tra tính liên tục thời gian của `timeline.segments`.

2. **Xuất ảnh xem trước dải băng (Strip Inspection):**
   ```bash
   prstudio preview-strip configs/money_rollercoaster.json --out debug/strip_preview.png --show-mask
   ```
   * Xuất ra ảnh ghép cạnh nhau: bên trái là `VisualBuffer`, bên phải là lớp phủ `AudioMask` (vùng có âm thanh tô màu đỏ bán trong suốt) giúp kiểm tra nhanh bố cục và vùng tắt/mở tiếng mà không cần render cả video.

3. **Xuất nhanh âm thanh hoặc đoạn video nháp:**
   ```bash
   prstudio render configs/money_rollercoaster.json --audio-only
   prstudio render configs/money_rollercoaster.json --preview-range 38.0 45.0 --resolution 1280x720
   ```
   * Cho phép kiểm tra đúng đoạn chuyển mốc (ví dụ `00:38`–`00:45`) trong vài giây thay vì render toàn bộ 2 phút.

4. **Render chính thức & Render hàng loạt (Batch Mode):**
   ```bash
   prstudio render configs/money_rollercoaster.json
   prstudio batch configs/batch_queue/ --workers 1 --gpu-encode
   ```
   * Lưu ý: Với GPU encode (`h264_nvenc`) và ModernGL, nên chạy tuần tự từng video (`--workers 1`) hoặc tối đa 2 luồng để tránh tranh chấp VRAM và băng thông mã hóa NVENC.

5. **Khởi tạo nhanh dự án từ thư mục ảnh (Auto-Scaffold):**
   ```bash
   prstudio init-from-folder assets/my_flags/ --preset full_width_art --out configs/flags_project.json
   ```
   * Tự động quét toàn bộ file `.png` trong thư mục theo thứ tự tên, sinh sẵn mảng `strip.items` vào file JSON để tiết kiệm thời gian nhập liệu thủ công.

## 2. Thiết kế Local Web UI (Bọc trên Python Core)

Chỉ triển khai ở Giai đoạn 4 sau khi CLI chạy ổn định. Sử dụng **Gradio** (nhanh gọn, 100% Python) với 4 tab chức năng:

* **Tab 1 — Project & Assets:** Chọn preset mẫu (`3-column`, `2-column VS`, `Full-Width`), kéo thả thư mục ảnh, gán nhãn text/màu sắc và bật/tắt công tắc `Audible` theo từng mốc.
* **Tab 2 — Timeline & Audio:** Chỉnh sửa bảng các chặng Ping-Pong / Speed Curve, chọn SoundFont `.sf2`, chọn chế độ âm thanh (`True Pixel` / `Scale Quantized` / `External MIDI`), nút nghe thử đoạn audio 10 giây.
* **Tab 3 — Visual & Camera:** Thanh trượt chỉnh góc nghiêng `pitch_deg`, `fov_deg`, `visible_rows`, bật/tắt Fog & Bloom, chuyển nhanh khung hình `16:9` $\leftrightarrow$ `9:16` kèm cửa sổ xem trước 1 khung hình tĩnh tại giây $t$ bất kỳ.
* **Tab 4 — Render Queue:** Nút Export JSON, nút Render Full Video, xem log trực tiếp từ FluidSynth/FFmpeg và phát lại video thành phẩm.
