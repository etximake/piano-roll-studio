# Piano Roll Studio — Bộ Tài Liệu Thiết Kế Kỹ Thuật (Phương án A: Python Core)

Tài liệu thiết kế hoàn chỉnh cho hệ thống tạo video tự động theo phong cách **Image-to-MIDI (MIDI Art) kết hợp 3D Perspective Piano Roll Visualizer**, mở rộng đa thể loại thông qua cấu hình JSON.

## 1. Phạm vi & Nguyên lý cốt lõi

* **[Sự kiện đã xác minh]** Phân tích mẫu tham chiếu (`Money Rollercoaster $0 -> $1,000,000`) cho thấy cơ chế hoạt động không phải va chạm vật lý 3D, mà là một **dải băng pixel art rộng 88 cột** cuộn trên mặt phẳng phối cảnh 3D xuống bàn phím 88 phím (`A0`–`C8`).
* Các đặc tính kỹ thuật then chốt cần tái hiện và mở rộng:
  1. **Tách biệt Hiển thị và Âm thanh (`VisualBuffer` vs `AudioMask`):** Cho phép kiểm soát từng layer (ví dụ: chữ màu trắng không sáng phím, không phát tiếng; sang mốc giá trị mới đổi màu xanh/vàng và bật phát tiếng).
  2. **Time-Remap đồng bộ tuyệt đối:** Mọi pha tăng tốc Ping-Pong (từ `1x` lên `17x+`) đều dùng chung một hàm toán học $y(t)$ cho cả bộ sinh MIDI và bộ render GPU, giữ nguyên cao độ nốt (không méo pitch như tua nhanh video).
  3. **Mở rộng đa thể loại qua Config JSON:** Không hardcode nội dung; đổi thể loại (Progression, VS 2 phe, Cờ/Logo, Video-to-MIDI, Shorts `9:16` / Long-form `16:9`) chỉ bằng cách nạp preset JSON + thư mục asset + SoundFont `.sf2`.

## 2. Danh mục tài liệu trong gói thiết kế

| Tệp tin | Vai trò |
| :--- | :--- |
| `docs/01_architecture_overview.md` | Kiến trúc 4 module, sơ đồ luồng dữ liệu, thiết kế cấu trúc mở rộng đa thể loại |
| `docs/02_strip_and_content_engine.md` | Module 1: Tạo dải băng 88 cột, `AudioMask`, ánh xạ tọa độ phím thực tế, Auto-Pixelizer |
| `docs/03_audio_midi_engine.md` | Module 2: Hàm thời gian $y(t)$, thuật toán quét RLE sang MIDI, 3 chế độ âm thanh, FluidSynth & Mastering |
| `docs/04_gpu_renderer_and_muxer.md` | Module 3 & 4: ModernGL headless, phép chiếu phối cảnh, dựng bàn phím 88 phím và pipe thẳng sang FFmpeg |
| `docs/05_cli_and_ui_spec.md` | Đặc tả giao diện dòng lệnh (CLI) cho batch render và giao diện web nội bộ |
| `docs/06_implementation_roadmap_and_qa.md` | Lộ trình triển khai 4 giai đoạn, checklist kiểm thử đồng bộ AV, ma trận rủi ro và ngoại lệ |
| `specs/project_config.schema.json` | JSON Schema (Draft 2020-12) chuẩn để kiểm định cấu hình đầu vào |
| `specs/preset_money_rollercoaster.json` | Cấu hình mẫu tái hiện cơ chế video tham chiếu (`16:9`, 3 cột, 7 lượt Ping-Pong) |
| `specs/preset_vs_shorts.json` | Cấu hình mẫu mở rộng (`9:16` Shorts, 2 cột đối kháng, chế độ Scale-Quantized) |
| `specs/piano_88_geometry.json` | Bảng tọa độ toán học chuẩn hóa `[0.0..1.0]` cho đủ 88 phím (52 trắng, 36 đen) |
| `blueprints/*.glsl` | Mã nguồn mẫu Fragment Shader (GLSL 330 core) cho Highway 3D và Bàn phím 88 phím |
| `blueprints/folder_structure_scaffold.txt` | Cây thư mục mã nguồn Python sẵn sàng khởi tạo dự án |
| `requirements_spec.txt` | Danh sách thư viện Python và công cụ hệ thống (FFmpeg, FluidSynth, SoundFont) |

## 3. Stack Công nghệ (Phương án A)

* **Ngôn ngữ:** Python 3.11+
* **Xử lý mảng & ảnh:** `NumPy`, `Pillow`
* **Cấu hình & kiểm định:** `Pydantic v2`, `jsonschema`, `Typer`
* **Âm thanh & MIDI:** `Mido` + `FluidSynth` (CLI offline rendering) + `FFmpeg` (Audio mastering)
* **Đồ họa GPU & xuất video:** `ModernGL` (OpenGL 3.3 Core headless) pipe raw RGB24 trực tiếp qua `stdin` của `FFmpeg` (`libx264` hoặc `h264_nvenc`).
