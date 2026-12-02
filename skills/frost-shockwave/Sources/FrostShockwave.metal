#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Frost Shockwave —— 点一下，从手指处荡开一团柔软的雾，扫过的地方露出新页面，最后屏幕四周的光晕闪一下。
// 配合 FrostShockwave.swift 使用（SwiftUI layerEffect，iOS 17+ / macOS 14+）。
//
// 这一层画的是"旧页面的快照"，盖在已经打开的新页面上面：
// 1. 波前是"平躺的一圈"：屏幕上是一个压扁、微斜的椭圆（aspect、angle），从 origin 往外推；
// 2. 透镜：波前里侧往里压、外侧被拉开，幅度很小（几点），只是"有一点点扭曲"；
// 3. 色散：红、蓝沿法线往相反两边偏，绿居中；
// 4. 一道宽而柔的光带（一段高斯，σ 很大），颜色从外侧到里侧渐变；
// 5. 快照里亮度陡变的地方（卡片边、分割线）在波峰经过时像玻璃斜边：多折一点、亮一下；
// 6. 光带后面快照变透明（柔边）→ 直接露出底下的新页面，并留一层很淡的色慢慢褪；
// 7. 收尾：屏幕四周一圈彩色光晕（圆角矩形，贴边最亮），颜色沿一圈转，闪一下就没。
// 深色外观用"加光"（screen / 相加），浅色外观用"淡染"。输出是预乘 alpha。
//
// 椭圆距离 d = length(rotate(p − origin) / (1, aspect))，和 Swift 端 FrostShockwaveMath.ellipticDistance 必须同一条式子。

struct FswWave {
    float2 origin;
    float cosA;
    float sinA;
    float aspect;
};

static float2 fswLocal(float2 p, FswWave w) {
    float2 v = p - w.origin;
    float2 q = float2(w.cosA * v.x - w.sinA * v.y, w.sinA * v.x + w.cosA * v.y);
    return float2(q.x, q.y / w.aspect);
}

static half fswLuma(half4 c) { return dot(c.rgb, half3(0.299h, 0.587h, 0.114h)); }

/// 参数（都由 FrostShockwaveOverlay 传入）：
/// origin 起点；angle 椭圆转角（弧度，负 = 右上倾）；aspect 竖/横；
/// lead 光带中心半径；width 透镜那一圈宽；strength 透镜峰值（点）；chroma 色散峰值（点）；
/// bandWidth 光带高斯 σ（点）；bandAlpha 光带透明度；cOuter/cMid/cInner/cPale 四个色（外→里，最后一个最浅）；
/// dark 1 = 深色外观；reveal 露出圈半径；revealSoft 露出圈柔边；wash 留下那层淡色的浓度；
/// edgeGlow 收尾光晕亮度；q 时间进度（可 > 1）；cornerRadius 屏幕圆角；size 这一层的尺寸。
[[ stitchable ]] half4 frostShockwave(float2 position, SwiftUI::Layer layer,
                                      float2 origin, float angle, float aspect,
                                      float lead, float width, float strength, float chroma,
                                      float bandWidth, float bandAlpha,
                                      half4 cOuter, half4 cMid, half4 cInner, half4 cPale,
                                      float dark,
                                      float reveal, float revealSoft,
                                      float wash, float edgeGlow, float q, float cornerRadius,
                                      float2 size) {
    FswWave w = { origin, cos(-angle), sin(-angle), aspect };
    float2 local = fswLocal(position, w);
    float d = length(local);
    float2 lo = float2(0.5), hi = max(size - 0.5, lo);

    // 椭圆法线（d 的梯度），转回屏幕坐标
    float2 gl = d > 0.5 ? float2(local.x, local.y / aspect) : float2(0.0);
    float2 n = float2(w.cosA * gl.x + w.sinA * gl.y, -w.sinA * gl.x + w.cosA * gl.y);
    float nl = length(n);
    n = nl > 1e-4 ? n / nl : float2(0.0);

    // 露出：光带后面快照变透明（f = 1 完全露出新页面）
    float f = 1.0 - smoothstep(reveal - revealSoft, reveal, d);
    float keep = 1.0 - f;

    // 透镜 + 色散 + 玻璃斜边（只在波前附近算）
    float x = (d - lead) / max(width, 1.0);
    float crest = exp(-x * x);
    half4 color;
    float edge = 0.0;
    if (abs(x) < 3.2 && strength > 0.01 && keep > 0.001) {
        float e = 1.5;
        half lx = fswLuma(layer.sample(clamp(position + float2(e, 0), lo, hi)))
                - fswLuma(layer.sample(clamp(position - float2(e, 0), lo, hi)));
        half ly = fswLuma(layer.sample(clamp(position + float2(0, e), lo, hi)))
                - fswLuma(layer.sample(clamp(position - float2(0, e), lo, hi)));
        edge = clamp(float(length(half2(lx, ly))) * 3.0, 0.0, 1.0);

        float lens = -x * exp(-x * x) * 2.33 * strength * (1.0 + edge * 0.8);
        float2 off = n * lens;
        float ch = chroma * crest;
        half4 g = layer.sample(clamp(position - off, lo, hi));
        half4 r = layer.sample(clamp(position - off + n * ch, lo, hi));
        half4 b = layer.sample(clamp(position - off - n * ch, lo, hi));
        color = half4(r.r, g.g, b.b, 1.0h);
    } else {
        color = layer.sample(position);
    }
    half3 rgb = color.rgb;

    // 一道光带：一段高斯，颜色按带内位置 里(inner) → 中(mid) → 外(outer)
    float bx = (d - lead) / max(bandWidth, 1.0);
    float band = exp(-bx * bx) * bandAlpha;
    float t = smoothstep(-1.6, 1.6, bx);
    half3 glow = t < 0.5 ? mix(cInner.rgb, cMid.rgb, half(t * 2.0)) : mix(cMid.rgb, cOuter.rgb, half(t * 2.0 - 1.0));

    float sparkle = edge * crest * keep * clamp(strength / 8.0, 0.0, 1.0);

    // 光带后面留一层淡色（靠近起点偏 inner，往外偏 outer），随时间褪
    float behind = f * wash;
    half3 washC = mix(cInner.rgb, cOuter.rgb, half(smoothstep(0.0, max(lead, 1.0), d)));
    washC = mix(washC, cMid.rgb, 0.4h);

    // 收尾：屏幕四周彩色光晕（圆角矩形 SDF，贴边最亮），颜色沿一圈转
    float edgeA = 0.0;
    half3 edgeC = half3(0.0h);
    if (edgeGlow > 0.001) {
        float2 half_ = size * 0.5;
        float2 pc = position - half_;
        float rr = min(cornerRadius, min(half_.x, half_.y));
        float2 qd = abs(pc) - (half_ - rr);
        float sdf = length(max(qd, 0.0)) + min(max(qd.x, qd.y), 0.0) - rr;   // 里面为负
        float inset = max(-sdf, 0.0);
        edgeA = edgeGlow * (0.85 * exp(-inset / 7.0) + 0.45 * exp(-inset / 28.0));
        float ang = atan2(pc.y, pc.x) / 6.2831853 + 0.5 + q * 0.35;
        float a4 = fract(ang) * 4.0;
        half3 cs[4] = { cOuter.rgb, cMid.rgb, cInner.rgb, cPale.rgb };
        int i0 = int(floor(a4)) % 4;
        int i1 = (i0 + 1) % 4;
        edgeC = mix(cs[i0], cs[i1], half(smoothstep(0.0, 1.0, fract(a4))));
        edgeA = clamp(edgeA, 0.0, 1.0);
    }

    if (dark > 0.5) {
        half3 g = min(glow * half(band) + cInner.rgb * half(sparkle * 0.9), half3(1.0h));
        half3 snap = 1.0h - (1.0h - rgb) * (1.0h - g);                       // screen：只加光
        half3 outRGB = snap * half(keep) + glow * half(band * f) + washC * half(behind);
        float outA = keep + (band * f + behind) * (1.0 - keep);
        outRGB += edgeC * half(edgeA);
        outA = outA + edgeA * (1.0 - outA);
        return half4(min(outRGB, half3(1.0h)), half(clamp(outA, 0.0, 1.0)));
    } else {
        half3 snap = mix(rgb, rgb * glow, half(band * 0.55));                 // 淡染
        snap = mix(snap, glow, half(band * 0.18));
        snap = mix(snap, half3(1.0h), half(sparkle * 0.45));
        float ga = band * 0.45 * f;
        float wa = behind * 0.7;
        half3 outRGB = snap * half(keep) + glow * half(ga) + washC * half(wa);
        float outA = keep + (ga + wa) * (1.0 - keep);
        outRGB = outRGB * half(1.0 - edgeA) + edgeC * half(edgeA);
        outA = outA + edgeA * (1.0 - outA);
        return half4(outRGB, half(clamp(outA, 0.0, 1.0)));
    }
}
