#version 460 core
#include <flutter/runtime_effect.glsl>

// One cloud of the day sky, painted into a picture of its own that then drifts across.
precision highp float;

uniform vec2 uSize;
uniform float uSeed;
uniform float uThin;    // 1 flattened into wisps
uniform float uAlpha;
uniform vec3 uSide;     // where the light comes from (x, y), and how low it is
uniform vec4 uLit;
uniform vec4 uShade;
uniform vec4 uRim;

out vec4 fragColor;

float hash(vec2 p) {
  vec3 q = fract(vec3(p.xyx) * .1031);
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * f * (f * (f * 6. - 15.) + 10.);
  return mix(mix(hash(i), hash(i + vec2(1., 0.)), u.x),
             mix(hash(i + vec2(0., 1.)), hash(i + vec2(1., 1.)), u.x), u.y);
}

float fbm(vec2 p) {
  float v = 0., a = .5;
  for (int i = 0; i < 6; i++) {
    v += a * noise(p);
    p = mat2(1.6, 1.2, -1.2, 1.6) * p + 3.7;
    a *= .5;
  }
  return v;
}

float density(vec2 q) {
  // heaped on top, flat below
  float x = q.x * .92;
  float top = .50 * exp(-x * x * 2.0) + .20 * exp(-pow((x - .42) * 3.2, 2.)) + .16 * exp(-pow((x + .46) * 3.0, 2.));
  float y = q.y + .02;
  float body = y < 0. ? 1. + y / max(top, .02) : 1. - y / mix(.13, .20, uThin);
  body = min(body, (1. - abs(x)) * 2.4);
  float n = fbm(q * vec2(2.6, 3.6 + uThin * 5.) + uSeed);
  return body * .95 + (n - .52) * 1.75;
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 q = (p / uSize - .5) * 2.;
  q.y *= mix(.72, 1.35, uThin);
  vec2 edge = 1. - smoothstep(vec2(.74), vec2(.99), abs((p / uSize - .5) * 2.));
  float d = density(q);
  float a = smoothstep(.05, .85, d) * edge.x * edge.y;
  if (a <= .002) {
    fragColor = vec4(0.);
    return;
  }
  // brighter where there is less cloud between here and the light
  float ahead = density(q + uSide.xy * .16) * .6 + density(q + uSide.xy * .34) * .4;
  float light = clamp(.62 + (d - ahead) * .85, 0., 1.);
  light = mix(light, light * (1. - .45 * smoothstep(-.10, .22, q.y)), 1. - uThin);
  vec3 c = mix(uShade.rgb, uLit.rgb, light);
  c = mix(c, uRim.rgb, uRim.a * clamp(smoothstep(.0, .22, q.y) * .75 + (1. - smoothstep(.1, .5, d)) * .55, 0., 1.));
  a *= uAlpha * mix(1., .55, uThin);
  fragColor = vec4(c * a, a);
}
