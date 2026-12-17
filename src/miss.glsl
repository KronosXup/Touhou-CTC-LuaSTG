#version 410 core
// 2.01 uses the shot's RGB with a binary mask for the miss fade.
uniform sampler2D sampler0;
layout(std140) uniform engine_data { vec4 size; vec4 viewport; };
layout(std140) uniform user_data { vec4 threshold; };
layout(location=0) out vec4 color;
void main() {
    ivec2 p = min(ivec2(gl_FragCoord.xy), ivec2(size.xy) - 1);
    vec4 s = texelFetch(sampler0, p, 0);
    color = s.a > threshold.x ? vec4(s.rgb, 1.0) : vec4(0.0);
}
