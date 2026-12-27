#version 460 core
#include <flutter/runtime_effect.glsl>

// The still sky: its gradient with the hour's light, the glow of the low sun and of the moon, high thin clouds by
// day, and the Milky Way at night. Painted once a minute into a picture (see StillSky), never on every frame.
// Its own fine grain stands in for the phone's dithering, which showed as a mesh over the dark sky.
precision highp float;

uniform vec2 uSize;
uniform float uHorizon;   // where the land meets the sky, from the top
uniform float uStars;     // 0 day - 1 night
uniform float uMilky;     // the Milky Way, 0-1
uniform float uWarm;      // how much the low sun colours the haze
uniform float uCirrus;    // high thin clouds, 0-1
uniform float uVeil;      // the shade behind the numbers
uniform vec3 uSun;        // x, y, how much of its light is in the sky
uniform vec3 uMoon;       // x, y, how much of its light is in the sky
uniform vec4 uC0;
uniform vec4 uC1;
uniform vec4 uC2;
uniform vec4 uC3;
uniform vec4 uC4;
uniform vec4 uC5;
uniform vec4 uTint;       // the hour's colour, strength in a
uniform vec4 uHazeA;
uniform vec4 uHazeB;
uniform vec4 uAir;        // the pale air over the mountains
uniform vec4 uGlow;       // the colour of the low sun's glow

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
  for (int i = 0; i < 5; i++) {
    v += a * noise(p);
    p = mat2(1.6, 1.2, -1.2, 1.6) * p + 7.3;
    a *= .5;
  }
  return v;
}

vec3 gradient(float t) {
  t = clamp(t, 0., 1.) * 5.;
  vec3 c = mix(uC0.rgb, uC1.rgb, smoothstep(0., 1., t));
  c = mix(c, uC2.rgb, smoothstep(1., 2., t));
  c = mix(c, uC3.rgb, smoothstep(2., 3., t));
  c = mix(c, uC4.rgb, smoothstep(3., 4., t));
  return mix(c, uC5.rgb, smoothstep(4., 5., t));
}

float blob(vec2 p, vec2 c, vec2 r) {
  vec2 d = (p - c) / r;
  return exp(-dot(d, d) * 2.4);
}

vec3 screen(vec3 a, vec3 b) { return 1. - (1. - a) * (1. - b); }

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 s = uSize;
  float unit = min(s.x, s.y);
  float up = clamp(p.y / uHorizon, 0., 1.4);

  vec3 c = gradient(p.y / s.y);
  c = mix(c, uTint.rgb, uTint.a * mix(.55, 1., smoothstep(0., .6, p.y / s.y)));

  // two wide soft clouds of colour
  c = mix(c, uHazeA.rgb, uHazeA.a * blob(p, vec2(.06 * s.x, .20 * s.y), vec2(.72 * s.x, .42 * s.y)));
  c = mix(c, uHazeB.rgb, uHazeB.a * blob(p, vec2(.98 * s.x, .72 * s.y), vec2(.84 * s.x, .48 * s.y)));

  // the paler air low over the mountains
  float low = smoothstep(.45, 1.0, up);
  c = mix(c, uAir.rgb, uAir.a * low * low);

  // the low sun lights the haze along the horizon, widest where it stands
  if (uWarm > .001) {
    vec2 d = vec2((p.x - uSun.x) / (s.x * .95), (p.y - uHorizon) / (s.y * .27));
    float g = exp(-dot(d, d) * 2.2);
    float band = exp(-pow((p.y - uHorizon) / (s.y * .11), 2.));
    c = screen(c, uGlow.rgb * uWarm * (.62 * g + .20 * band));
  }

  // sunlight scattered around the sun
  if (uSun.z > .001) {
    float d = length(p - uSun.xy) / unit;
    c = screen(c, mix(vec3(1., .96, .86), uGlow.rgb, uWarm) * uSun.z * (.46 * exp(-d * 6.5) + .30 * exp(-d * 2.4) + .08 * exp(-d * .9)));
  }

  // high thin clouds, combed by the wind
  if (uCirrus > .001) {
    vec2 q = vec2(p.x + p.y * .35, p.y * 2.6 - p.x * .5) / unit;
    float w = fbm(q * vec2(1.1, 2.2) + 3.1);
    float comb = fbm(vec2(q.x * 1.3 + w * 1.6, q.y * 5.5 + w * 2.2) + 11.);
    float k = smoothstep(.50, .86, comb * .62 + w * .5) * smoothstep(0., .18, up) * (1. - smoothstep(.62, .98, up));
    vec3 lit = mix(vec3(1.), uGlow.rgb * 1.05 + .08, uWarm * .75);
    c = mix(c, lit, k * uCirrus);
  }

  // night
  if (uStars > .001) {
    // the air's own faint glow, uneven, stronger towards the horizon
    float veil = fbm(p / unit * 1.7 + 21.);
    c += vec3(.010, .020, .026) * uStars * (veil - .35) * (1. + 1.6 * low);

    if (uMilky > .001) {
      vec2 a = vec2(-.12 * s.x, .60 * s.y), b = vec2(1.12 * s.x, .015 * s.y);
      vec2 u = normalize(b - a);
      vec2 d = p - a;
      float along = dot(d, u) / unit, across = dot(d, vec2(-u.y, u.x)) / unit;
      across += (fbm(vec2(along * 1.4, 4.)) - .5) * .16;
      float width = .15 + .05 * sin(along * 2.1 + .6);
      float v = across / width;
      float body = exp(-v * v * 1.25);
      float grain = fbm(vec2(along * 4.2, across * 6.5) + 40.);
      float fine = fbm(vec2(along * 13., across * 17.) + 9.);
      float light = body * (.30 + 1.05 * smoothstep(.28, .82, grain)) * (.72 + .56 * fine);
      // the dark lanes of dust along its middle
      float lane = smoothstep(.44, .70, fbm(vec2(along * 3.1 + 2., across * 8.5) + 70.)) * exp(-v * v * 3.4);
      light *= 1. - .72 * lane;
      float core = exp(-pow((along - 1.35) / .62, 2.)) * exp(-v * v * 2.6);
      vec3 col = mix(vec3(.52, .62, .92), vec3(1., .86, .74), clamp(core * .9 + .18 * (grain - .4), 0., 1.));
      float clear = 1. - smoothstep(.62, 1.02, up);
      c += col * light * uMilky * clear * (.16 + .13 * core);
    }
    if (uMoon.z > .001) {
      float d = length(p - uMoon.xy) / unit;
      c += vec3(.60, .68, .88) * uMoon.z * (.13 * exp(-d * 3.4) + .035 * exp(-d * 1.2));
    }
  }

  // a soft shade behind the header and the numbers, so they stay crisp over any sky
  float shade = uVeil * (.17 * blob(p, vec2(.5 * s.x, .5 * s.y), vec2(.62 * s.x, .24 * s.y))
      + .20 * (1. - smoothstep(0., .22 * s.y, p.y)) * (1. - uStars * .7));
  c *= 1. - shade;

  // grain: a triangle of one step either side, so no band and no mesh shows
  float g = hash(p * 3.7 + .5) + hash(p * 5.3 + 17.) - 1.;
  fragColor = vec4(clamp(c + g * 1.15 / 255., 0., 1.), 1.);
}
