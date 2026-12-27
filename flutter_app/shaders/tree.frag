#version 460 core
#include <flutter/runtime_effect.glsl>

// The big tree, painted once a minute in full detail, bent by the breeze and by a touch: only the picture is bent
// on a frame, no leaf is drawn again.
precision highp float;

uniform vec2 uSize;     // the picture on the screen
uniform vec2 uFoot;     // the tree's foot in it
uniform float uUnit;    // one unit of the tree on the screen
uniform float uTime;
uniform float uBreeze;  // 0 still
uniform float uMark;
uniform float uReeds;
uniform vec4 uT0;       // touches: where (tree units), how far it is pushed now, how wide it is felt
uniform vec4 uT1;
uniform vec4 uT2;
uniform vec4 uT3;
uniform sampler2D uTree;

out vec4 fragColor;

float push(vec4 t, vec2 q) {
  vec2 d = q - t.xy;
  return t.z * (.24 + .76 * exp(-dot(d, d) / (2. * t.w * t.w)));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 q = (p - uFoot) / uUnit;
  float up = clamp(-q.y / 112., 0., 1.);
  float limb = up * up * (1.6 - .6 * up);

  float gust = sin(uTime * .62) * .6 + sin(uTime * 1.13 + 1.3) * .4;
  float lean = gust * 1.15 * limb;
  // the small leaves tremble on their own beat
  float a = q.x * .23 + q.y * .17, b = q.x * -.19 + q.y * .29;
  float out1 = smoothstep(.30, .62, up);
  vec2 tremble = vec2(sin(uTime * 2.3 + a * 2.1) + .6 * sin(uTime * 3.7 + b * 2.9),
                      cos(uTime * 2.0 + b * 2.3) * .7) * .20 * out1;
  float shove = (push(uT0, q) + push(uT1, q) + push(uT2, q) + push(uT3, q)) * pow(up, 1.35) * 2.3;
  float low = 1. - smoothstep(12., 24., -q.y);
  float reed = uReeds * low * clamp(-q.y / 16., 0., 1.) * smoothstep(11., 15., abs(q.x));

  vec2 move = (vec2(lean, -abs(lean) * .06) + tremble) * uBreeze;
  move += vec2(shove + reed, abs(shove) * .10);
  vec2 uv = (p - move * uUnit) / uSize;
  if (uv.x <= 0. || uv.x >= 1. || uv.y <= 0. || uv.y >= 1.) {
    fragColor = vec4(0.);
    return;
  }
  float edge = 1. - uMark * .5;
  vec4 m = texture(uTree, vec2(.5, edge));
  float upright = step(.5, m.r - m.g);
  float v = uv.y * (1. - uMark);
  fragColor = texture(uTree, vec2(uv.x, mix(1. - v, v, upright)));
}
