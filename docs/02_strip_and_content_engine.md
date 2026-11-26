# 02. Module 1: Strip & Content Engine

Module 1 chịu trách nhiệm biến file `project.json` và thư mục hình ảnh thành 2 bộ đệm đồng bộ: **`VisualBuffer`** (hiển thị) và **`AudioMask`** (kích hoạt âm thanh & đèn phím).

## 1. Quy ước hệ tọa độ Dải băng (Strip Coordinate System)

* **Trục ngang ($X$):** Có đúng **88 cột logic**, đánh số `col = 0` (`A0`, MIDI 21) đến `col = 87` (`C8`, MIDI 108).
* **Trục dọc ($Y$):**
  * `y = 0` là mép dưới cùng của dải băng (item đầu tiên chạm bàn phím trước).
  * `y` tăng dần lên trên theo thứ tự danh sách `strip.items` trong file JSON.
  * Thêm `lead_in_rows` (các hàng rỗng ở đầu) để item đầu tiên trượt từ chân trời xuống đàn thay vì xuất hiện đột ngột ở khung hình `00:00`.
  * Thêm `lead_out_rows` (các hàng rỗng ở cuối) nếu muốn item cuối trôi qua hẳn bàn phím.

### Xử lý độ phân giải ngang: Pixel Art vs HD Image
* **Chế độ Pixel Art (`width = 88 px`):** Mỗi cột tương ứng đúng 1 pixel ngang. Khi nạp vào GPU với bộ lọc `GL_NEAREST`, từng khối pixel hiển thị sắc nét tuyệt đối như video gốc.
* **Chế độ Hybrid / HD (`width = 88 * S`, với $S \in \{4, 8, 12\}$):**
  * `VisualBuffer` có độ rộng $88 	imes S$ để giữ chi tiết mịn cho ảnh HD/vector hoặc chữ sắc nét.
  * `AudioMask` luôn giữ kích thước chuẩn hóa về đúng **88 cột** bằng phép gộp mẫu (downsample theo từng cụm $S$ pixel, hoặc chỉ lấy mẫu biên/đỉnh sáng nhất).

## 2. Cấu trúc dữ liệu đầu ra

```python
# VisualBuffer: mảng NumPy shape (H_strip, W_visual, 4), dtype=np.uint8 (RGBA)
# AudioMask: mảng NumPy shape (H_strip, 88), gồm 3 kênh:
#   - audible:      bool   (True = phát tiếng và kích hoạt phím nếu bật cờ)
#   - velocity:     uint8  (0..127, độ mạnh gõ phím MIDI)
#   - midi_channel: uint8  (0..15, phân tách nhạc cụ hoặc tách track)
#   - key_rgb:      uint8[3] (Màu đại diện của cột đó tại hàng y để tô phím đàn)
```

### Tái hiện cơ chế bật/tắt cột giữa của video gốc
Khi vẽ từng layer của một item lên dải băng:
1. Vẽ ảnh/chữ lên `VisualBuffer` tại các pixel có `alpha >= alpha_threshold`.
2. Chỉ cập nhật `AudioMask[y, col]` khi `layer.audible == True`.
3. Nếu `layer.audible == False` (như nhãn `$0`–`$950` màu trắng trong video mẫu), pixel vẫn xuất hiện trên `VisualBuffer` để người xem đọc được, nhưng `AudioMask.audible` giữ nguyên `False` $\Rightarrow$ **không sinh nốt MIDI** và **không làm sáng phím đàn** (khi `require_audible_for_highlight = True`).

## 3. Ánh xạ hình học 88 phím thực tế (`key_aligned` vs `uniform_88`)

**[Sự kiện đã xác minh]** Trên bàn phím piano 88 phím thật:
* 52 phím trắng chia đều toàn bộ bề ngang màn hình: độ rộng mỗi phím trắng là $W = 1 / 52 pprox 0.019231$.
* 36 phím đen nằm trên ranh giới giữa các cặp phím trắng (không có phím đen giữa `E–F` và `B–C`).

Nếu vẽ dải băng chia đều 88 cột (`uniform_88`) rồi áp thẳng lên bàn phím thật, cột thứ `k` sẽ bị lệch khỏi vị trí phím đàn thực tế (độ lệch tích lũy lớn nhất ở vùng giữa).

### Giải pháp Lookup Table (LUT 1D)
Sử dụng bảng tọa độ trong `specs/piano_88_geometry.json`:
1. Tạo một mảng LUT 1D kích thước `1024` (hoặc bằng bề rộng video) đại diện cho tọa độ ngang màn hình $x \in [0, 1]$.
2. Với mỗi vị trí $x$, xác định phím đàn tương ứng (`key_idx` trong `0..87`) dựa trên ưu tiên:
   * Nếu $x$ rơi vào phạm vi `[x_min, x_max]` của một phím đen $	o$ chọn `key_idx` của phím đen đó (hoặc phân chia vùng theo trung điểm giữa các tâm `x_center` liền kề để mỗi phím chiếm đúng một dải dọc liên tục không chồng lấn).
   * **[Nhận định có căn cứ]** Cách phân chia theo **trung điểm giữa 2 tâm phím liên tiếp** (`Voronoi 1D` trên 88 giá trị `x_center`):
     $$b_i = rac{x\_center[i] + x\_center[i+1]}{2}$$
     đảm bảo 88 dải dọc liền kề nhau không bị che khuất, đồng thời tâm của mỗi cột pixel trên mặt phẳng 3D đi thẳng vào đúng tâm phím trắng/đen bên dưới.
3. Đẩy mảng LUT `u_x_to_col_lut` (giá trị `col_idx / 88.0`) lên GPU để Fragment Shader tra cứu trực tiếp với chi phí $O(1)$.

## 4. Bộ xử lý Asset tự động (`Auto-Pixelizer` & `Text Renderer`)

* **Sprite / HD Image Loader:**
  1. Đọc ảnh PNG/WebP có kênh Alpha.
  2. Tự động cắt viền trong suốt thừa (`auto-trim bounding box`).
  3. Co giãn tỷ lệ giữ nguyên aspect ratio vừa khít `zone_width` và `item.row_height`:
     * Dùng `Image.Resampling.NEAREST` nếu là pixel art có sẵn.
     * Dùng `Image.Resampling.LANCZOS` sau đó lượng tử hóa màu (`quantize(colors=max_colors, method=FASTOCTREE)`) nếu nạp ảnh HD và bật `pixelize.enabled = True`.
  4. Áp ngưỡng `alpha_threshold` để loại bỏ viền mờ bán trong suốt (tránh tạo ra các nốt MIDI rác ở rìa hình).
* **Pixel Text Renderer:**
  * Dùng font pixel bitmap hoặc font TrueType nhỏ với chế độ vẽ **tắt khử răng cưa (1-bit bitmap mask)** trong Pillow (`fontmode = "1"`).
  * Tự động co cỡ chữ hoặc báo cảnh báo nếu chuỗi văn bản vượt quá độ rộng cột của `layout_zone`.
