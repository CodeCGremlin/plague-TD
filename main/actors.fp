#version 140
in vec2 uv;
flat in float sprite_id;
out vec4 color;
uniform sampler2D texture0;
void main() {
    if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) discard;
    if (sprite_id < 0.0) {
        color=vec4(0.26,0.095,0.17,-sprite_id);
    } else if (sprite_id >= 8.0) {
        color = texture(texture0, vec2((226.0 + (sprite_id - 8.0) * 4.0) / 256.0, 0.5));
    } else {
        color = texture(texture0, vec2((sprite_id * 32.0 + clamp(uv.x * 32.0, 0.5, 31.5)) / 256.0, uv.y));
    }
}
