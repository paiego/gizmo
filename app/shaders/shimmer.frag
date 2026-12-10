#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform vec4 uBaseColor;
uniform float uStopCount;
uniform vec4 uStop0;
uniform vec4 uStop1;
uniform vec4 uStop2;
uniform vec4 uStop3;
uniform float uPhaseOffsetScale;
uniform float uPeriodJitterDepth;
uniform float uBrightnessSwing;
uniform float uStepVsBlend;
uniform float uBlendSharpness;
uniform float uStepCount;
uniform float uGrainFrequency;
uniform float uCoverageThreshold;
uniform float uBiasAngle;
uniform float uBiasWeight;
uniform float uSaturationCap;
uniform float uWhitenCap;
uniform float uInstanceSeed;
uniform float uPixelBlockSize;

out vec4 fragColor;

float hash21(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

float sampleStops(float t) {
  vec4 stops[4];
  stops[0] = uStop0;
  stops[1] = uStop1;
  stops[2] = uStop2;
  stops[3] = uStop3;
  float n = abs(uStopCount) + 1.0;
  float idx = clamp(t, 0.0, 1.0) * n;
  int i0 = int(floor(idx));
  int i1 = min(i0 + 1, 3);
  float f = fract(idx);
  if (uStepVsBlend > 0.5) {
    f = step(0.5, f);
  } else {
  float sharp = max(uBlendSharpness, 0.0001);
  f = pow(f, 1.0 / sharp);
  }
  vec4 c0 = stops[i0];
  vec4 c1 = stops[i1];
  return dot(mix(c0, c1, f), vec4(0.299, 0.587, 0.114, 0.25));
}

void main() {
  float block = max(uPixelBlockSize, 1.0);
  vec2 frag = FlutterFragCoord().xy;
  vec2 samplePx;
  if (block <= 1.0) {
    samplePx = frag;
  } else {
    vec2 blockPx = floor(frag / block) * block;
    samplePx = blockPx + vec2(block * 0.5);
  }
  vec2 uv = samplePx / max(uSize, vec2(1.0));
  vec2 centered = (uv - 0.5) * 2.0;
  float ang = uBiasAngle * 6.2831853;
  vec2 dir = vec2(cos(ang), sin(ang)) * uBiasWeight + vec2(0.0, 1.0);
  float along = dot(centered, normalize(dir + vec2(0.0001)));
  float grain = hash21(uv * (uGrainFrequency * 120.0 + 1.0) +
      vec2(uInstanceSeed * 0.001, uTime * 0.1));
  float jitter = uPeriodJitterDepth * (grain - 0.5);
  float phase = uTime + uPhaseOffsetScale * 6.2831853 + jitter;
  float wave = sin(along * (uStepCount + 2.0) + phase);
  float band = 0.5 + 0.5 * wave;
  float stopMix = sampleStops(band);
  float cover = step(uCoverageThreshold, band + grain * 0.5);
  float bright = 1.0 + uBrightnessSwing * (band - 0.5);
  vec3 base = uBaseColor.rgb;
  vec3 tinted = mix(base, vec3(stopMix), uSaturationCap);
  vec3 lit = mix(tinted, vec3(1.0), uWhitenCap * band);
  lit *= bright;
  float alpha = uBaseColor.a * cover;
  fragColor = vec4(lit, alpha);
}