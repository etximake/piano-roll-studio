# 01. Kiến trúc Tổng thể Hệ thống (Architecture Overview)

## 1. Sơ đồ luồng dữ liệu (End-to-End Pipeline)

Hệ thống vận hành theo kiến trúc **Data-Driven Offline Pipeline** (xử lý ngoại tuyến theo từng khung hình chính xác, không phụ thuộc tốc độ thời gian thực của máy).

```text
                    ┌──────────────────────────────┐
                    │  project.json + Asset Folder │
                    └──────────────┬───────────────┘
                                   │ (Validate via Pydantic / JSON Schema)
                                   ▼
┌─────────────────────────────────────────────────────────────────────────┐
│ MODULE 1: STRIP & CONTENT ENGINE (CPU - NumPy / Pillow)                 │
│  • Render sprites / pixel text / HD images vào layout 88 cột            │
│  • Xuất ra 2 mảng đồng kích thước (H_strip x W_strip):                  │
│      [A] VisualBuffer (RGBA uint8) : Dữ liệu màu hiển thị               │
│      [B] AudioMask    (Structured) : audible, velocity, midi_channel    │
└──────────────────┬───────────────────────────────────┬──────────────────┘
                   │                                   │
                   ▼                                   ▼
┌────────────────────────────────────┐  ┌─────────────────────────────────┐
│ MODULE 2: TIMELINE & AUDIO ENGINE  │  │ MODULE 3: GPU RENDERER          │
│  • Tính hàm đường cong tốc độ y(t) │  │  • Khởi tạo ModernGL Headless   │
│  • Quét RLE trên AudioMask theo y(t)  │  • Upload VisualBuffer + LUT    │
│  • (Tùy chọn) Scale Quantizer      │  │  • Loop frame f = 0 .. N-1:     │
│  • Ghi file .mid (Mido)            │  │      t = f / fps -> y = y(t)    │
│  • FluidSynth (.mid + .sf2 -> .wav)│  │      Cập nhật key_state[88]     │
│  • Mastering (Compressor + Limiter)│  │      Render Highway + Keyboard  │
└──────────────────┬─────────────────┘  └────────────────┬────────────────┘
                   │                                     │ (Raw RGB24 stream
                   │ (mastered.wav)                      │  qua stdin pipe)
                   ▼                                     ▼
┌─────────────────────────────────────────────────────────────────────────┐
│ MODULE 4: FFMPEG MUXER & ENCODER                                        │
│  • Nhận luồng rawvideo từ GPU + file mastered.wav                       │
│  • Mã hóa H.264 (libx264 hoặc h264_nvenc) + AAC 192-320kbps             │
│  • Xuất thành phẩm .mp4 (1080p/4K 60fps hoặc 9:16 Shorts)               │
└─────────────────────────────────────────────────────────────────────────┘
```

## 2. Nguyên tắc thiết kế cốt lõi (Single Source of Truth)

1. **Một hàm thời gian duy nhất (`TimelineCurve`):**
   * Cả Module 2 (âm thanh) và Module 3 (hình ảnh) bắt buộc gọi cùng một đối tượng `TimelineCurve`.
   * Tại bất kỳ thời điểm $t$ nào (tính bằng giây), vị trí hàng đang chạm mép trên bàn phím là $y = Y(t)$.
   * Do đó, sai lệch đồng bộ hình–tiếng (A/V Drift) về mặt lý thuyết bằng $0$ dù video dài bao nhiêu phút hay tăng tốc lên $20	imes$.
2. **Không ghi ảnh trung gian ra ổ cứng:**
   * Thay vì lưu hàng chục nghìn file `.png` cho từng frame, bộ đệm pixel (`framebuffer.read()`) từ ModernGL được đẩy thẳng qua `subprocess.Popen` (`stdin=PIPE`) vào FFmpeg. Điều này giảm tối đa I/O ổ đĩa và tăng tốc độ xuất file.
3. **Tách hoàn toàn Logic nội dung khỏi Engine:**
   * Engine không biết "tiền", "cờ quốc gia" hay "nhân vật" là gì. Engine chỉ xử lý các `LayoutZone` (phạm vi cột trong `0..87`) và `Layer` (`sprite`, `pixel_text`, `hd_image`, `solid_bar`).

## 3. Ma trận mở rộng đa thể loại (Multi-Genre Matrix)

Nhờ tách cấu hình khỏi mã nguồn, cùng một bộ code có thể sản xuất 5 dòng nội dung khác nhau:

| Thể loại video | Layout Zone | Chế độ âm thanh (`audio.mode`) | Chế độ màu phím | Khung hình |
| :--- | :--- | :--- | :--- | :--- |
| **Progression / Evolution** (giống video gốc) | 3 cột (Icon + Nhãn + Biểu cảm) | `true_pixel_midi` (bật/tắt cột giữa theo mốc) | `exact_pixel_rgb` | `16:9` hoặc `9:16` |
| **Versus / Tier Comparison** | 2 cột đối kháng + vạch ngăn giữa | `scale_quantized_midi` (Pentatonic/Minor) | `exact_pixel_rgb` | `9:16` (Shorts) |
| **Flags / Logos / Pixel Art** | 1 cột Full-Width (`0..87`) | `scale_quantized_midi` hoặc `true_pixel_midi` | `exact_pixel_rgb` | `16:9` |
| **HD Image / Meme Parade** | 1–2 cột kết hợp `pixelize: false` | `external_midi_sync` (nhạc trend `.mid`) | `fixed_accent_color` | `9:16` |
| **Video-to-MIDI Animation** | 1 cột trích xuất từng frame từ GIF/MP4 | `true_pixel_midi` + giới hạn polyphony | `exact_pixel_rgb` | `16:9` |

## 4. Yêu cầu tài nguyên hệ thống

* **CPU:** Đa nhân khuyến nghị (FluidSynth và FFmpeg x264 tận dụng tốt đa luồng).
* **GPU:** Bất kỳ GPU hỗ trợ OpenGL 3.3+ (NVIDIA RTX/GTX, AMD Radeon hoặc iGPU hiện đại). Nếu có GPU NVIDIA, bật `"codec": "h264_nvenc"` để giảm tải CPU khi encode.
* **RAM:** Dải băng 88 cột (hoặc độ phân giải cao hơn) cao 10.000 pixel RGBA chỉ chiếm dưới 4 MB (với 88px ngang) hoặc ~40 MB (với 1024px ngang), rất nhẹ cho hệ thống 16–32 GB RAM.
