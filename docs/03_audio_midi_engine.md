# 03. Module 2: Timeline Curve & Audio/MIDI Engine

Module 2 chuyển đổi `AudioMask` và danh sách chặng tốc độ (`timeline.segments`) thành tệp âm thanh `.wav` hoàn chỉnh, đồng bộ từng mili-giây với video.

## 1. Mô hình toán học đường cong thời gian (`TimelineCurve`)

Mỗi chặng `segment_k` trong `timeline.segments` định nghĩa:
* Khoảng thời gian: $[t_0, t_1]$ (giây).
* Khoảng vị trí chuẩn hóa trên dải băng: $[p_0, p_1] \subset [0, 1]$ (trong đó $p_1 > p_0$ là chạy xuôi, $p_1 < p_0$ là chạy ngược).
* Hàm làm mượt $E(u)$ với $u = rac{t - t_0}{t_1 - t_0} \in [0, 1]$:
  * `linear`: $E(u) = u$
  * `ease_in_quad`: $E(u) = u^2$
  * `ease_out_quad`: $E(u) = 1 - (1 - u)^2$
  * `ease_in_out`: $E(u) = 3u^2 - 2u^3$
  * `exponential`: $E(u) = rac{e^{k u} - 1}{e^k - 1}$ (với $k = 3.0$)

Vị trí hàng thực trên dải băng tại thời điểm $t$:
$$y(t) = \left[ p_0 + (p_1 - p_0) \cdot E(u) ight] \cdot (H_{	ext{strip}} - 1)$$

**Hàm nghịch đảo cục bộ $t_k(y)$:**
Vì mọi hàm easing trên đều đơn điệu trên từng chặng $k$, với mỗi hàng nguyên $y$ nằm giữa $y_{	ext{start}}$ và $y_{	ext{end}}$ của chặng $k$, ta tính chính xác thời điểm $t$ mà hàng $y$ chạm vào mép phím đàn bằng hàm nghịch đảo $E^{-1}$ (hoặc tìm kiếm nhị phân 20 vòng lặp đạt sai số $< 10^{-6}$ giây).

## 2. Thuật toán quét RLE sinh nốt MIDI (Run-Length Encoding Scanner)

Để tránh tạo ra hàng triệu nốt rời rạc 1-pixel gây nặng MIDI và méo tiếng:

1. Duyệt từng chặng `segment_k` trong `timeline.segments`:
   * Xác định chiều quét `direction = +1` (xuôi) hoặc `-1` (ngược).
   * Với từng cột phím `col` $\in [0..87]$:
     * Quét liên tục các hàng dọc theo chiều của chặng.
     * Khi gặp `AudioMask[y, col].audible == True` và trạng thái trước đó là `False`: ghi nhận `y_on = y`, lưu `velocity` và `channel`.
     * Khi gặp `False` (hoặc đổi `midi_channel`, hoặc kết thúc chặng): ghi nhận `y_off = y`.
     * Ánh xạ cặp `(y_on, y_off)` sang thời gian thực `(t_on, t_off)` bằng hàm nghịch đảo $t_k(y)$.
2. **Xử lý ở tốc độ cao (Pha tăng tốc 10x–20x):**
   * **Ngưỡng độ dài tối thiểu (`min_note_duration_ms`):** Nếu $(t_{	ext{off}} - t_{	ext{on}}) < 15	ext{ ms}$, tự động kéo dài `t_off = t_on + 0.015` (chặn không vượt quá `t_on` của nốt kế tiếp trên cùng phím) để bộ tổng hợp âm thanh đủ thời gian phát ra âm sắc thay vì tạo tiếng lách tách ("click").
   * **Giảm tải mật độ (Density Throttling):** Nếu trong 1 cửa sổ `100ms` số lượng sự kiện `note_on` vượt quá `max_note_density_per_sec / 10`, ưu tiên giữ lại các nốt có `velocity` cao nhất hoặc biên trái/phải của vật thể để tránh tràn bộ đệm MIDI.

## 3. Ba chế độ âm thanh (Mở rộng đa thể loại)

### Chế độ 1: `true_pixel_midi` (Giống hệt video gốc)
* Ánh xạ trực tiếp `midi_pitch = 21 + col` (phím nào chạm pixel thì kêu đúng cao độ phím đó).
* Khi chạy tốc độ 1x: nghe rõ từng cụm hợp âm tương ứng hình dáng sprite.
* Khi chạy tốc độ 15x–20x: mật độ dày đặc tạo hiệu ứng Black MIDI / synth rít cao trào.

### Chế độ 2: `scale_quantized_midi` (Tối ưu độ dễ nghe cho mọi hình ảnh)
* Thay vì dùng đủ 12 bán âm (chromatic) dễ gây chói tai khi hình ảnh có nhiều pixel liền nhau, hệ thống ánh xạ `col` sang nốt gần nhất thuộc gam nhạc đã chọn (ví dụ `A Pentatonic Minor`: `A, C, D, E, G`).
* **[Nhận định có căn cứ]** Cần lưu ý: nếu gộp nhiều cột pixel gần nhau về cùng 1 `midi_pitch`, bộ sinh MIDI phải chạy bước **khử trùng lặp nốt (Overlap Deduplication)** để không gửi 2 lệnh `note_on` trùng cao độ tại cùng 1 thời điểm (gây nhân đôi biên độ âm thanh). Phần hình ảnh bàn phím vẫn có thể giữ nguyên sáng theo cột gốc hoặc gom theo phím đã lượng tử hóa.

### Chế độ 3: `external_midi_sync` (Nạp nhạc có sẵn cho thể loại ảnh HD / Meme)
* Bỏ qua bước sinh MIDI từ pixel; nạp trực tiếp file `.mid` nhạc thật do người dùng cung cấp.
* Tốc độ cuộn dải băng được tính tự động sao cho các item hoặc mốc chuyển cảnh trùng với phách (beat/bar) trích xuất từ tempo map của file `.mid`.
* Bàn phím đàn phía dưới sáng theo nốt thực tế đang vang lên trong file `.mid`, trong khi dải băng phía trên chạy hình ảnh minh họa theo chủ đề.

## 4. Ghi file MIDI, Tổng hợp FluidSynth & Mastering

1. **Độ phân giải MIDI (Ticks Per Beat):**
   * Dùng `mido` với tempo cố định `120 BPM` (`500,000 us/beat`) và `ticks_per_beat = 960` (tương đương ~0.52 ms/tick) hoặc `4800` để đảm bảo độ chính xác cực cao ở pha tốc độ 20x.
   * Sắp xếp toàn bộ sự kiện `(abs_tick, priority, msg)` trong đó `note_off` luôn có độ ưu tiên đứng trước `note_on` nếu trùng tick trên cùng một phím.
2. **Render Offline bằng FluidSynth CLI:**
   ```bash
   fluidsynth -ni -F raw_audio.wav -r 48000 -o synth.polyphony=128 -g 0.6 soundfonts/grand_piano.sf2 timeline.mid
   ```
   * Tham số `-g 0.6` (gain) cố tình giảm biên độ đầu ra trước khi vào mastering để tạo khoảng dư (headroom), chống vỡ tiếng kỹ thuật số ngay tại bước tổng hợp.
   * Tham số `-o synth.polyphony=128` chặn tràn CPU/clipping khi có hàng trăm nốt chồng lên nhau.
3. **Chuỗi hậu kỳ âm thanh (Audio Mastering qua FFmpeg):**
   ```bash
   ffmpeg -y -i raw_audio.wav -af "acompressor=threshold=-16dB:ratio=4:attack=5:release=60,alimiter=limit=-1.0dB:attack=2:release=40,loudnorm=I=-14:TP=-1.0:LRA=11" mastered.wav
   ```
   * Đảm bảo độ lớn âm lượng đạt chuẩn YouTube (`-14 LUFS`, True Peak `-1.0 dBTP`), cân bằng giữa pha đầu thưa nốt và pha cuối cực dày nốt.
