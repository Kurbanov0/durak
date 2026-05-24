shader_type canvas_item;

// Cold midnight radial: deep blue ink with a frost-pool flush and a colder
// glacier shimmer, finished with a soft vignette. Pairs with the "frost"
// palette in themes.gd.

uniform vec3 base_color   : source_color = vec3(0.020, 0.031, 0.055);   // #050810
uniform vec4 ice_color    : source_color = vec4(0.314, 0.529, 0.733, 0.16);  // #5087bb @ ~0x29
uniform vec4 frost_color  : source_color = vec4(0.486, 0.690, 0.812, 0.30);  // #7cb0cf
uniform vec4 vignette     : source_color = vec4(0.004, 0.008, 0.020, 0.95);

void fragment() {
    vec2 uv = UV;

    // Ice flush — ellipse at (75%, 45%), 60%×70%
    vec2 d1 = (uv - vec2(0.75, 0.45)) / vec2(0.60, 0.70);
    float ice = smoothstep(0.55, 0.0, length(d1));

    // Glacier pool — ellipse at (30%, 60%)
    vec2 d2 = (uv - vec2(0.30, 0.60)) / vec2(0.85, 0.85);
    float glow = smoothstep(0.65, 0.0, length(d2));

    // Vignette — soft fall-off from centre to edge
    vec2 d3 = (uv - vec2(0.5)) / vec2(1.0);
    float vig = smoothstep(0.35, 1.0, length(d3));

    vec3 col = base_color;
    col = mix(col, ice_color.rgb,   ice  * ice_color.a);
    col = mix(col, frost_color.rgb, glow * frost_color.a);
    col = mix(col, vignette.rgb,    vig  * vignette.a);

    COLOR = vec4(col, 1.0);
}
