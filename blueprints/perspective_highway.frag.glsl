#version 330 core

// Blueprint Fragment Shader: 3D Perspective Piano Roll Highway
// Input: UV của khung hình phía trên bàn phím (uv.x in [0..1], uv.y in [0..1] từ đáy lên đỉnh)

in vec2 v_uv;
out vec4 fragColor;

uniform sampler2D u_strip_tex;        // Texture VisualBuffer (Width = W_strip, Height = H_strip)
uniform sampler1D u_x_to_col_lut;     // Lookup table ánh xạ X chuẩn hóa [0..1] -> cột strip [0..1] (khớp tâm 88 phím)

uniform float u_scroll_row;           // Hàng hiện tại đang chạm mép trên bàn phím y(t)
uniform float u_strip_height;         // Tổng số hàng pixel của dải băng
uniform float u_visible_rows;         // Số hàng nhìn thấy trước mắt theo trục sâu
uniform float u_perspective_strength; // Hệ số hội tụ phối cảnh (ví dụ 1.8 - 2.6)
uniform int   u_use_perspective;      // 1 = 3D Perspective, 0 = 2D Top-Down

uniform int   u_fog_enabled;
uniform float u_fog_start;            // Độ sâu bắt đầu phủ sương [0..1]
uniform float u_fog_end;              // Độ sâu tối đa [0..1]
uniform vec3  u_fog_color;            // Màu nền / màu sương mù (0..1)
uniform vec3  u_bg_color;

void main() {
    float depth_t = v_uv.y; // 0.0 tại mép tiếp giáp phím đàn, 1.0 tại chân trời trên cùng

    float proj_x = v_uv.x;
    float row_offset = depth_t * u_visible_rows;

    if (u_use_perspective == 1) {
        // Phép chiếu phẳng giả lập nghiêng 3D (Plane Perspective Projection)
        // Khi depth_t tăng -> chiều ngang thu hẹp về tâm 0.5 và khoảng cách dọc nén lại theo quy luật 1/(1 - k*y)
        float z_denom = max(0.08, 1.0 - depth_t * 0.78);
        float scale_x = mix(1.0, u_perspective_strength, depth_t);

        proj_x = (v_uv.x - 0.5) * scale_x + 0.5;
        if (proj_x < 0.0 || proj_x > 1.0) {
            fragColor = vec4(u_bg_color, 1.0);
            return;
        }

        // Phi tuyến theo chiều sâu giúp vật thể ở xa trượt chậm, càng gần đàn càng nhanh đúng luật phối cảnh
        float world_z = (1.0 / z_denom - 1.0) / (1.0 / 0.22 - 1.0);
        row_offset = world_z * u_visible_rows;
    }

    float target_row = u_scroll_row + row_offset;
    float strip_v = target_row / max(1.0, u_strip_height);

    vec3 color = u_bg_color;

    if (strip_v >= 0.0 && strip_v <= 1.0) {
        // Ánh xạ tọa độ X thực tế của phím sang cột pixel tương ứng trong dải băng
        float mapped_u = texture(u_x_to_col_lut, proj_x).r;
        vec4 texel = texture(u_strip_tex, vec2(mapped_u, strip_v));
        color = mix(u_bg_color, texel.rgb, texel.a);
    }

    if (u_fog_enabled == 1) {
        float fog_factor = smoothstep(u_fog_start, u_fog_end, depth_t);
        color = mix(color, u_fog_color, fog_factor);
    }

    fragColor = vec4(color, 1.0);
}
