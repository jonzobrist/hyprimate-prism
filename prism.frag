in highp vec3 tint;
flat in int face;
layout(location = 0) out vec4 color;

void main() {
    vec3 rgb = tint;
    if (face == 0) {
        rgb *= textureLod(sourceImage, hypr_uv, 0.0).rgb;
    } else if (face == 1) {
        rgb *= textureLod(destinationImage, hypr_uv, 0.0).rgb;
    } else if (face == 2) {
        vec2 p = hypr_uv * vec2(0.88, 0.83) + vec2(0.14, 0.19);
        float light = exp(-dot(p, p));
        rgb = mix(vec3(0.048, 0.060, 0.075), vec3(0.119, 0.147, 0.173), light);
    } else if (face == 3) {
        float edgeX = min(hypr_uv.x, 1.0 - hypr_uv.x);
        float edgeY = min(hypr_uv.y, 1.0 - hypr_uv.y);
        float rim = 1.0 - smoothstep(0.0, 0.025, min(edgeX, edgeY));
        rgb = mix(rgb, rgb * 1.45 + vec3(0.06, 0.09, 0.12), rim * 0.65);
    } else if (face == 4) {
        float rim = smoothstep(0.92, 1.0, hypr_uv.x);
        rgb = mix(rgb, rgb * 1.35 + vec3(0.04, 0.06, 0.08), rim * 0.55);
    }
    color = vec4(rgb, 1.0);
}
