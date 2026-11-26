#version 330 core

// Blueprint Fragment Shader: 88-Key Piano Overlay with Exact Pixel RGB Highlight
// Nhận state buffer 88 phần tử (Texture 1D 88x1 RGBA): RGB = màu kích hoạt, A = 1.0 nếu đang sáng, 0.0 nếu tắt.

in vec2 v_uv; // v_uv.x in [0..1] ngang màn hình, v_uv.y in [0..1] chiều cao vùng đàn (0 = đáy, 1 = mép trên tiếp giáp highway)
out vec4 fragColor;

uniform sampler1D u_key_state_tex;    // 88 texels (RGBA8) cập nhật mỗi frame từ hàng y(t)
uniform float u_black_key_height;     // Mặc định 0.62 (chiếm 62% tính từ mép trên xuống)
uniform float u_black_key_width_ratio;// Mặc định 0.60

// Kiểm tra phím trắng thứ w_idx (0..51) tương ứng chỉ số phím nào trong 0..87
// Lưu ý: Trong bản production, nên truyền thêm 2 texture LUT 1D (white_lut[52], black_lut[52]) từ Python để tránh vòng lặp.
uniform sampler1D u_white_key_lut;    // 52 texels: r = key_index / 87.0
uniform sampler1D u_black_key_lut;    // 52 texels: r = key_index / 87.0 nếu có phím đen ở ranh giới trái, g = 1.0 nếu tồn tại

void main() {
    float white_pos = v_uv.x * 52.0;
    int w_idx = clamp(int(floor(white_pos)), 0, 51);
    float local_x = fract(white_pos);

    // 1. Mặc định vẽ phím trắng + khe phân cách 1px
    float white_key_norm = texelFetch(u_white_key_lut, w_idx, 0).r;
    vec4 w_state = texture(u_key_state_tex, white_key_norm);

    vec3 base_color = vec3(0.95, 0.95, 0.95);
    if (w_state.a > 0.5) {
        base_color = w_state.rgb;
    }

    // Viền phân cách giữa các phím trắng
    if (local_x < 0.04 || local_x > 0.96) {
        base_color *= 0.25;
    }

    // 2. Kiểm tra vùng phím đen (nằm ở nửa trên bàn phím: v_uv.y >= 1.0 - u_black_key_height)
    float half_bw = u_black_key_width_ratio * 0.5;
    if (v_uv.y >= (1.0 - u_black_key_height)) {
        // Kiểm tra phím đen nằm ở ranh giới bên trái của phím trắng hiện tại
        if (local_x < half_bw) {
            vec2 b_left = texelFetch(u_black_key_lut, w_idx, 0).rg;
            if (b_left.g > 0.5) {
                vec4 b_state = texture(u_key_state_tex, b_left.r);
                base_color = (b_state.a > 0.5) ? b_state.rgb : vec3(0.06, 0.06, 0.06);
                // Viền mảnh cho phím đen
                if (local_x > half_bw - 0.03 || v_uv.y < (1.0 - u_black_key_height + 0.03)) {
                    base_color *= 0.35;
                }
            }
        }
        // Kiểm tra phím đen nằm ở ranh giới bên phải (tức ranh giới trái của phím trắng w_idx + 1)
        else if (local_x > (1.0 - half_bw) && w_idx < 51) {
            vec2 b_right = texelFetch(u_black_key_lut, w_idx + 1, 0).rg;
            if (b_right.g > 0.5) {
                vec4 b_state = texture(u_key_state_tex, b_right.r);
                base_color = (b_state.a > 0.5) ? b_state.rgb : vec3(0.06, 0.06, 0.06);
                if (local_x < (1.0 - half_bw + 0.03) || v_uv.y < (1.0 - u_black_key_height + 0.03)) {
                    base_color *= 0.35;
                }
            }
        }
    }

    // Đường viền mỏng ngăn cách giữa highway và đỉnh bàn phím
    if (v_uv.y > 0.975) {
        base_color = vec3(0.12, 0.12, 0.12);
    }

    fragColor = vec4(base_color, 1.0);
}
