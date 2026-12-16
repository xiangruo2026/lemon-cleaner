#include <metal_stdlib>
using namespace metal;

// GPU port of the CPU SDF glow (commit 84d8c17), itself a port of the
// composer-glow.js fragment shader. Every pixel is evaluated independently:
// rounded-rect SDF, arc-length perimeter parameter, periodic Google spectrum,
// comet envelope, 9-tap tangential blur, core / rim / tight halo / wide bloom.

constant float PI_F = 3.14159265359f;

static inline float fract1(float x) { return x - floor(x); }
static inline float circDist(float u, float b) { return fract1(u - b + 0.5f) - 0.5f; }

static inline float smoothstepSafe(float edge0, float edge1, float x) {
    if (edge1 <= edge0) { return x < edge0 ? 0.0f : 1.0f; }
    float t = clamp((x - edge0) / (edge1 - edge0), 0.0f, 1.0f);
    return t * t * (3.0f - 2.0f * t);
}

static inline float toSRGB(float c) { return pow(max(c, 0.0f), 1.0f / 2.2f); }

static inline float sdRoundedBox(float px, float py, float bx, float by, float r) {
    float qx = fabs(px) - (bx - r);
    float qy = fabs(py) - (by - r);
    float ox = max(qx, 0.0f);
    float oy = max(qy, 0.0f);
    return sqrt(ox * ox + oy * oy) + min(max(qx, qy), 0.0f) - r;
}

// Reference boxArcParam, y-up, origin at center. Returns s in [0, 1).
static inline float boxArcParam(float px, float py, float bx, float by, float r) {
    float hx = max(0.001f, bx - r);
    float hy = max(0.001f, by - r);
    float qArc = 0.5f * PI_F * r;
    float perim = 4.0f * hx + 4.0f * hy + 2.0f * PI_F * r;
    float s = 0.0f;
    if (py < -hy && fabs(px) <= hx) {
        s = px + hx;
    } else if (px > hx && py < -hy) {
        float a = atan2(py + hy, px - hx);
        s = 2.0f * hx + r * (a + 0.5f * PI_F);
    } else if (px > hx && fabs(py) <= hy) {
        s = 2.0f * hx + qArc + (py + hy);
    } else if (px > hx && py > hy) {
        float a = atan2(py - hy, px - hx);
        s = 2.0f * hx + qArc + 2.0f * hy + r * a;
    } else if (py > hy && fabs(px) <= hx) {
        s = 2.0f * hx + 2.0f * qArc + 2.0f * hy + (hx - px);
    } else if (px < -hx && py > hy) {
        float a = atan2(py - hy, px + hx);
        s = 4.0f * hx + 2.0f * qArc + 2.0f * hy + r * (a - 0.5f * PI_F);
    } else if (px < -hx && fabs(py) <= hy) {
        s = 4.0f * hx + 3.0f * qArc + 2.0f * hy + (hy - py);
    } else if (px < -hx && py < -hy) {
        float a = atan2(py + hy, px + hx);
        s = 4.0f * hx + 3.0f * qArc + 4.0f * hy + r * (a + PI_F);
    } else {
        float dy = hy - fabs(py);
        float dx = hx - fabs(px);
        if (dy < dx) {
            s = py < 0.0f ? (px + hx) : (2.0f * hx + 2.0f * qArc + 2.0f * hy + (hx - px));
        } else {
            s = px > 0.0f ? (2.0f * hx + qArc + (py + hy)) : (4.0f * hx + 3.0f * qArc + 2.0f * hy + (hy - py));
        }
    }
    return fract1(s / perim);
}

static inline float smoothCometEnvelope(float s, float center, float arcRatio) {
    float halfArc = clamp(arcRatio * 0.5f, 0.075f, 0.5f);
    float delta = fabs(circDist(s, center));
    float feather = max(0.14f, halfArc * 0.46f);
    float edge = max(0.02f, halfArc - feather * 0.25f);
    float lo = edge - feather * 0.75f;
    float hi = min(0.5f, edge + feather * 0.45f);
    if (delta <= lo) { return 1.0f; }
    if (delta >= hi) { return 0.0f; }
    float t = (delta - lo) / max(0.0001f, hi - lo);
    return 1.0f - t * t * (3.0f - 2.0f * t);
}

static inline float3 sampleGooglePeriodic(float u, float4 weights) {
    float3 cRed = pow(float3(0.918f, 0.263f, 0.208f), 2.2f);
    float3 cYellow = pow(float3(0.984f, 0.737f, 0.020f), 2.2f);
    float3 cGreen = pow(float3(0.204f, 0.659f, 0.325f), 2.2f);
    float3 cBlue = pow(float3(0.259f, 0.522f, 0.957f), 2.2f);
    float3 cBlueHi = pow(float3(0.365f, 0.608f, 1.000f), 2.2f);

    float wB = max(0.0f, weights.x);
    float wG = max(0.0f, weights.y);
    float wY = max(0.0f, weights.z);
    float wR = max(0.0f, weights.w);
    float sum = max(0.0001f, wB + wG + wY + wR);
    float nb = wB / sum, ng = wG / sum, ny = wY / sum, nr = wR / sum;

    float b0 = 0.0f;
    float b1 = nr;
    float b2 = nr + ny;
    float b3 = nr + ny + ng;

    float s0 = smoothstepSafe(-max(0.0005f, min(nb, nr) * 0.44f), max(0.0005f, min(nb, nr) * 0.44f), circDist(u, b0));
    float s1 = smoothstepSafe(-max(0.0005f, min(nr, ny) * 0.44f), max(0.0005f, min(nr, ny) * 0.44f), circDist(u, b1));
    float s2 = smoothstepSafe(-max(0.0005f, min(ny, ng) * 0.44f), max(0.0005f, min(ny, ng) * 0.44f), circDist(u, b2));
    float s3 = smoothstepSafe(-max(0.0005f, min(ng, nb) * 0.44f), max(0.0005f, min(ng, nb) * 0.44f), circDist(u, b3));
    float mRed = nr > 0.0001f ? s0 * (1.0f - s1) : 0.0f;
    float mYellow = ny > 0.0001f ? s1 * (1.0f - s2) : 0.0f;
    float mGreen = ng > 0.0001f ? s2 * (1.0f - s3) : 0.0f;
    float mBlue = clamp(1.0f - mRed - mYellow - mGreen, 0.0f, 1.0f);

    float blueCenter = fract1(b3 + nb * 0.5f);
    float bd = circDist(u, blueCenter) / max(0.08f, nb * 0.34f);
    float blueLift = exp(-bd * bd);
    float3 blueTone = cBlue + (cBlueHi - cBlue) * 0.45f * blueLift;
    return mRed * cRed + mYellow * cYellow + mGreen * cGreen + mBlue * blueTone;
}

// returns (premultiplied rgb, envelope)
static inline float4 evalBorderLight(float s, float phase, float arcRatio, float4 weights) {
    float env = smoothCometEnvelope(s, phase, arcRatio);
    float colorU = fract1(s - phase + 0.5f);
    float3 rgb = sampleGooglePeriodic(colorU, weights);
    return float4(rgb * env, env);
}

static inline float4 sampleDiffusedLight(float s, float outerSdfCss, float sharpNorm, float phase, float arcRatio, float4 weights) {
    float tangScale = 1.05f + (0.44f - 1.05f) * sharpNorm;
    float sigma = (0.005f + max(outerSdfCss, 0.0f) * 0.00145f) * tangScale;
    float4 acc = float4(0.0f);
    float wSum = 0.0f;
    for (int i = -4; i <= 4; i++) {
        float fi = float(i);
        float w = exp(-0.5f * (fi * fi) / (1.85f * 1.85f));
        float offset = fi * sigma * 0.62f;
        float4 c = evalBorderLight(fract1(s + offset), phase, arcRatio, weights);
        acc += c * w;
        wSum += w;
    }
    return acc / wSum;
}

// size: view size in points. params0: (scale, cornerRadius, margin, phase).
// params1: (arcRatio, lineWidth, glowIntensity, brightness). params2: (sharpness, isLight, 0, 0).
static half4 glowBody(float2 position, half4 src,
                                        float2 size, float4 params0, float4 params1, float4 params2, float4 weights) {
    float dpr = max(1.0f, params0.x);
    float margin = params0.z;
    float phase = params0.w;
    float arcRatio = params1.x;
    float lineWidth = params1.y;
    float glowIntensity = params1.z;
    float brightness = params1.w;
    float sharpness = params2.x;
    bool isLight = params2.y > 0.5f;

    float panelW = size.x - 2.0f * margin;
    float panelH = size.y - 2.0f * margin;
    if (panelW <= 4.0f || panelH <= 4.0f) { return half4(0); }
    float radius = min(params0.y, min(panelW, panelH) / 2.0f - 1.0f);
    float halfW = panelW / 2.0f;
    float halfH = panelH / 2.0f;
    float cx = size.x / 2.0f;
    float cy = size.y / 2.0f;

    float sharpNorm = clamp(sharpness, 0.0f, 1.0f);
    float bright = clamp(brightness, 0.5f, 2.2f);
    float haloGain = max(0.0f, glowIntensity);

    float coreHalf = clamp(lineWidth * (0.68f + (0.40f - 0.68f) * sharpNorm), 0.38f, 2.4f);
    float aaEdge = max(0.58f / dpr, 1.65f + (0.34f - 1.65f) * sharpNorm);
    float rimSpread = 3.4f + (0.95f - 3.4f) * sharpNorm;
    float rimInnerSpread = 1.4f + (0.45f - 1.4f) * sharpNorm;

    float haloRatio = haloGain / 0.92f;
    float ratioClamped = clamp(haloRatio, 0.0f, 1.0f);
    float hiBoost = clamp(haloRatio, 1.0f, 1.35f);
    float sharpSpreadScale = 1.55f + (0.34f - 1.55f) * sharpNorm;
    float tightSpread = (3.2f + (8.0f - 3.2f) * ratioClamped) * hiBoost * sharpSpreadScale;
    float innerSpread = 2.6f + (0.72f - 2.6f) * sharpNorm;
    float wideSpread = (7.2f + (22.0f - 7.2f) * ratioClamped) * hiBoost * sharpSpreadScale;
    float outerLimit = (38.0f + (114.0f - 38.0f) * ratioClamped) * hiBoost * (1.15f + (0.55f - 1.15f) * sharpNorm);
    float wideGain = pow(ratioClamped, 1.45f) * max(1.0f, haloRatio) * 0.92f * (1.28f + (0.20f - 1.28f) * sharpNorm);

    float maxOut = margin + 1.0f;
    float minIn = -3.0f;

    float rx = position.x - cx;
    float ry = cy - position.y;
    float d = sdRoundedBox(rx, ry, halfW, halfH, radius);
    if (d < minIn || d > maxOut) { return half4(0); }

    float s = boxArcParam(rx, ry, halfW, halfH, radius);
    float4 sharp = evalBorderLight(s, phase, arcRatio, weights);
    float4 diffused = haloGain > 0.001f
        ? sampleDiffusedLight(s, d, sharpNorm, phase, arcRatio, weights)
        : sharp;

    float absD = fabs(d);
    float core = 1.0f - smoothstepSafe(max(0.0f, coreHalf - aaEdge * 0.35f), coreHalf + aaEdge, absD);

    float rim;
    if (d >= 0.0f) {
        rim = exp(-d / rimSpread) * (0.42f + 0.16f * sharpNorm);
    } else {
        rim = exp(d / rimInnerSpread) * (isLight ? 0.14f : 0.22f) * (0.42f + 0.16f * sharpNorm);
    }

    float tightHalo = 0.0f;
    float wideBloom = 0.0f;
    if (haloGain > 0.001f) {
        if (d >= 0.0f) {
            tightHalo = exp(-d / tightSpread);
            float window = pow(clamp(1.0f - max(d, 0.0f) / max(8.0f, outerLimit), 0.0f, 1.0f), 2.15f);
            wideBloom = exp(-d / wideSpread) * window;
        } else {
            tightHalo = exp(d / innerSpread) * (isLight ? 0.05f : 0.10f) * (1.0f + (0.25f - 1.0f) * sharpNorm);
        }
    }

    float marginFade = 1.0f - smoothstepSafe(maxOut - 8.0f, maxOut, d);
    float whiteMix = (0.10f + (0.035f - 0.10f) * clamp((bright - 1.0f) / 1.2f, 0.0f, 1.0f)) * core;
    float3 coreLin = sharp.rgb + (sharp.a - sharp.rgb) * whiteMix;

    float3 outRGB = float3(0.0f);
    float outA = 0.0f;

    if (!isLight) {
        float nearEdge = 1.0f - smoothstepSafe(0.0f, 12.0f, max(0.0f, d));
        float coreGain = (1.35f + 0.22f * sharpNorm) * bright;
        float rimGain = 0.54f * bright * (0.72f + 0.28f * clamp(haloGain, 0.0f, 1.0f));
        float haloBrightMod = 0.84f + (1.16f - 0.84f) * clamp((bright - 0.5f) / 1.7f, 0.0f, 1.0f);
        float3 l = coreLin * (core * coreGain) + sharp.rgb * (rim * rimGain)
            + diffused.rgb * nearEdge * (tightHalo * 0.14f * haloGain * haloBrightMod + wideBloom * 0.035f * wideGain);
        float lumMax = max(l.r, max(l.g, l.b));
        float mappedMax = lumMax / (1.0f + lumMax * 0.20f);
        if (lumMax > 0.00001f) { l *= mappedMax / lumMax; }
        float lowTail = smoothstepSafe(0.0008f, 0.012f, mappedMax);
        outRGB = clamp(float3(toSRGB(l.r), toSRGB(l.g), toSRGB(l.b)) * lowTail, 0.0f, 1.0f);
        outA = max(outRGB.r, max(outRGB.g, outRGB.b));
        if (outA > 0.0015f) {
            outRGB /= outA;
        } else {
            outA = 0.0f;
        }
    } else {
        float tightW = tightHalo * 0.26f * haloGain;
        float wideW = wideBloom * 0.12f * wideGain;
        float coreAlphaGain = clamp(0.76f + 0.22f * bright + 0.06f * sharpNorm, 0.60f, 1.0f);
        float rimAlpha = rim * 0.30f * clamp(bright * 0.85f, 0.45f, 1.35f);
        outA = clamp((core * coreAlphaGain + rimAlpha) * sharp.a + (tightW + wideW) * diffused.a, 0.0f, 1.0f);
        if (outA > 0.0015f) {
            float coreWeight = core * (1.05f + 0.20f * bright) + rim * 0.42f * bright;
            float haloMix = tightHalo * 0.40f * haloGain + wideBloom * 0.24f * wideGain;
            float denom = max(0.001f, coreWeight * sharp.a + haloMix * diffused.a);
            float3 c = (sharp.rgb * coreWeight + diffused.rgb * haloMix) / denom;
            outRGB = clamp(float3(toSRGB(c.r), toSRGB(c.g), toSRGB(c.b)), 0.0f, 1.0f);
        } else {
            outA = 0.0f;
        }
    }

    outA *= marginFade;
    if (outA <= 0.0015f) { return half4(0); }
    return half4(half3(outRGB * outA), half(outA));
}

[[ stitchable ]] half4 ningmengFlowGlow(float2 position, half4 src,
                                        float2 size, float4 params0, float4 params1, float4 params2, float4 weights) {
    return glowBody(position, src, size, params0, params1, params2, weights);
}
