shader_type canvas_item;

// Layered radial gradient: deep ink with off-center wine flush and gentle
// warm pool, finished with a soft vignette. Mirrors the BgLayers CSS stack
// from the original noir-gothic mock.

uniform vec3 base_color   : source_color = vec3(0.020, 0.012, 0.016);  // #050304
uniform vec4 wine_color   : source_color = vec4(0.478, 0.114, 0.173, 0.13);  // #7a1d2c @ ~0x22
uniform vec4 warm_color   : source_color = vec4(0.078, 0.031, 0.031, 0.50);  // #140808 @ 0.5
uniform vec4 vignette     : source_color = vec4(0.0, 0.0, 0.0, 0.95);

void fragment() {
    vec2 uv = UV;

    // Wine flush — ellipse at (75%, 45%), 60%×70%
    vec2 d1 = (uv - vec2(0.75, 0.45)) / vec2(0.60, 0.70);
    float wine = smoothstep(0.55, 0.0, length(d1));

    // Warm pool — ellipse at (30%, 60%)
    vec2 d2 = (uv - vec2(0.30, 0.60)) / vec2(0.80, 0.80);
    float warm = smoothstep(0.60, 0.0, length(d2));

    // Vignette — soft fall-off from centre to edge
    vec2 d3 = (uv - vec2(0.5)) / vec2(1.0);
    float vig = smoothstep(0.35, 1.0, length(d3));

    vec3 col = base_color;
    col = mix(col, wine_color.rgb, wine * wine_color.a);
    col = mix(col, warm_color.rgb, warm * warm_color.a);
    col = mix(col, vignette.rgb,  vig  * vignette.a);

    COLOR = vec4(col, 1.0);
}
