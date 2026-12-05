// kitty'nin cursor_trail'inin karşılığı: imleç iki hücreden uzağa sıçrayınca eski
// yerinden yenisine incelen bir kuyruk bırakır, kuyruk ~180 ms'de imlece toplanır.
// Ghostty imleç uniform'ları (1.2+): iCurrentCursor/iPreviousCursor = (x, y, w, h)
// piksel, y imlecin ÜST kenarı (fragCoord gibi alttan yukarı).

const float DURATION = 0.18; // kitty cursor_trail_decay aralığı
const float MIN_JUMP = 2.0;  // hücre; kitty cursor_trail_start_threshold

float segment(vec2 p, vec2 a, vec2 b, out float h) {
    vec2 pa = p - a, ba = b - a;
    h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-4), 0.0, 1.0);
    return length(pa - ba * h);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    fragColor = texture(iChannel0, fragCoord / iResolution.xy);

    vec4 cur = iCurrentCursor, prev = iPreviousCursor;
    float t = clamp((iTime - iTimeCursorChange) / DURATION, 0.0, 1.0);
    vec2 head = cur.xy + cur.zw * vec2(0.5, -0.5);
    vec2 from = prev.xy + prev.zw * vec2(0.5, -0.5);
    if (t >= 1.0 || length(head - from) < cur.w * MIN_JUMP) return;

    // Kuyruk ease-out ile başa yetişir.
    vec2 tail = mix(from, head, 1.0 - pow(1.0 - t, 3.0));
    float h;
    float d = segment(fragCoord, tail, head, h);
    float width = cur.w * mix(0.08, 0.45, h); // kuyrukta ince, başta imleç boyu
    float a = (1.0 - smoothstep(width - 1.5, width, d)) * mix(0.15, 0.8, h) * (1.0 - t);
    fragColor.rgb = mix(fragColor.rgb, iCurrentCursorColor.rgb, a);
    fragColor.a = max(fragColor.a, a);
}
