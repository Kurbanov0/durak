shader_type canvas_item;

// Warm cream parchment with a golden-hour pour from the upper-right and a
// honey wash pooling in the lower-left. Mirrors BgLayersAmber from the
// original noir-gothic mock.

uniform vec3 base_color    : source_color = vec3(0.953, 0.878, 0.690);  // #f3e0b0
uniform vec4 sunlight      : source_color = vec4(1.0, 0.882, 0.627, 0.85);  // top-right
uniform vec4 honey_wash    : source_color = vec4(0.910, 0.745, 0.463, 0.55);  // bottom-left
uniform vec4 vignette      : source_color = vec4(0.627, 0.431, 0.157, 0.20);

void fragment() {
    vec2 uv = UV;

    // Sunlight pouring from the top-right (80%, 20%)
    vec2 d1 = (uv - vec2(0.80, 0.20)) / vec2(0.70, 0.60);
    float sun = smoothstep(0.60, 0.0, length(d1));

    // Honey wash pooling in the bottom-left (20%, 90%)
    vec2 d2 = (uv - vec2(0.20, 0.90)) / vec2(0.90, 0.70);
    float honey = smoothstep(0.65, 0.0, length(d2));

    // Soft amber vignette around the edges
    vec2 d3 = (uv - vec2(0.5)) / vec2(1.0);
    float vig = smoothstep(0.55, 1.0, length(d3));

    vec3 col = base_color;
    col = mix(col, sunlight.rgb,   sun   * sunlight.a);
    col = mix(col, honey_wash.rgb, honey * honey_wash.a);
    col = mix(col, vignette.rgb,   vig   * vignette.a);

    COLOR = vec4(col, 1.0);
}
