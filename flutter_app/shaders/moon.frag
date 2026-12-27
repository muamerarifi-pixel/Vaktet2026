#version 460 core
#include <flutter/runtime_effect.glsl>

// The Moon: a lit ball with its dark seas and craters, and a soft edge between its day and its night.
precision highp float;

uniform vec2 uCentre;
uniform float uRadius;
uniform float uPhase;   // -1 .. 1: where the edge of the light stands (1 - 2 * how much is lit)
uniform float uSide;    // 1 lit on the right, -1 on the left
uniform float uEarth;   // the faint light on its dark part
uniform float uAlpha;
uniform vec4 uColor;

out vec4 fragColor;

float hash(vec2 p) {
  vec3 q = fract(vec3(p.xyx) * .1031);
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * (3. - 2. * f);
  return mix(mix(hash(i), hash(i + vec2(1., 0.)), u.x),
             mix(hash(i + vec2(0., 1.)), hash(i + vec2(1., 1.)), u.x), u.y);
}

float spot(vec2 q, vec2 c, float r) { return 1. - smoothstep(r * .15, r * 1.35, length(q - c)); }

void main() {
  vec2 q = (FlutterFragCoord().xy - uCentre) / uRadius;
  float r = length(q);
  float inside = 1. - smoothstep(1. - 1.1 / uRadius, 1. + .4 / uRadius, r);
  if (inside <= 0.) {
    fragColor = vec4(0.);
    return;
  }
  float z = sqrt(max(0., 1. - min(r, 1.) * min(r, 1.)));
  vec3 n = vec3(q, z);
  // the light comes from the side, by the phase
  float s = sqrt(max(0., 1. - uPhase * uPhase));
  float lit = dot(n, normalize(vec3(uSide * s, 0., -uPhase)));
  float day = smoothstep(-.05, .22, lit) * (.72 + .28 * smoothstep(0., .8, lit));

  vec2 w = q + (vec2(noise(q * 5. + 3.), noise(q * 5. + 9.)) - .5) * .26;
  float seas = spot(w, vec2(-.34, -.34), .34) + spot(w, vec2(.24, -.30), .25) + spot(w, vec2(.38, -.02), .24)
             + spot(w, vec2(-.46, .10), .40) * .8 + spot(w, vec2(-.14, .32), .24) * .8 + spot(w, vec2(.60, -.26), .13);
  seas = clamp(seas, 0., 1.);
  float rough = noise(q * 9. + 2.) * .6 + noise(q * 21.) * .4;
  float ground = 1.02 - .25 * seas - .10 * rough;
  // a young crater in the south, with its rays
  vec2 t = q - vec2(-.08, .66);
  float rays = pow(max(0., cos(atan(t.y, t.x) * 7. + 1.)), 8.) * (1. - smoothstep(.1, .75, length(t)));
  ground += .16 * (1. - smoothstep(.03, .10, length(t))) + .07 * rays;

  vec3 c = uColor.rgb * ground * day + vec3(.55, .62, .80) * ground * uEarth * .8 * (1. - day);
  float a = inside * max(day, uEarth) * uAlpha;
  a = clamp(a, 0., 1.);
  fragColor = vec4(clamp(c, 0., 1.) * inside * uAlpha, a);
}
