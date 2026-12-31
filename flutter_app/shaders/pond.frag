#version 460 core
#include <flutter/runtime_effect.glsl>

// The lake: what stands behind it mirrored in moving water, darker towards the shore, with the path of light under
// the sun or the moon, and rings where it is touched. Only this strip of the screen is drawn on a frame.
precision highp float;

uniform vec2 uSize;     // the strip of water
uniform float uTime;
uniform float uDay;
uniform float uStrip;   // how tall the mirrored picture is, on the screen
uniform float uMark;    // the height of the picture's marked edge, as a part of it
uniform vec4 uDeep;
uniform vec4 uMist;     // the haze lying on the far water, how much in a
uniform vec4 uLight;    // the colour of the light's path, its strength in a
uniform float uLightX;
uniform vec4 uR0;       // rings: x, y, age in seconds, strength
uniform vec4 uR1;
uniform vec4 uR2;
uniform vec4 uR3;
uniform vec4 uR4;
uniform vec4 uR5;
uniform sampler2D uScene;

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

float height(vec2 w, float t) {
  float a = noise(w + vec2(t * .22, t * .34));
  float b = noise(w * 1.9 + vec2(-t * .31, t * .27) + 5.2);
  float c = noise(w * 3.7 + vec2(t * .42, -t * .18) + 1.7);
  return a * .55 + b * .30 + c * .15;
}

// a ring running outwards, seen lying on the water; adds the slope it gives the surface
vec2 ring(vec4 r, vec2 p, inout float shine) {
  if (r.w <= .001) return vec2(0.);
  vec2 d = (p - r.xy) * vec2(1., 2.7);
  float dist = length(d);
  float front = 5. + r.z * 40.;
  float x = dist - front;
  float env = exp(-x * x / (60. + 210. * r.z)) * smoothstep(-.5, 1.5, dist * .12) * exp(-r.z * 1.25) * r.w;
  float w = sin(x * .46);
  shine += max(w, 0.) * env;
  return d / max(dist, .001) * w * env;
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float d = clamp(p.y / uSize.y, 0., 1.);
  float t = uTime;

  // lying away from the eye: far water is small and flat, near water wide
  float z = 1. / (d * .95 + .0565);
  vec2 w = vec2((p.x / uSize.y - 1.6) * z * 1.15, z * 2.3);

  // patches of calm between patches of breeze
  float breeze = .35 + .65 * smoothstep(.30, .72, noise(w * .33 + vec2(t * .05, -t * .03)));
  float e = .09;
  float h0 = height(w * 1.7, t);
  vec2 slope = vec2(height(w * 1.7 + vec2(e, 0.), t) - h0, height(w * 1.7 + vec2(0., e), t) - h0) / e;
  slope *= breeze;

  float shine = 0.;
  vec2 touch = ring(uR0, p, shine) + ring(uR1, p, shine) + ring(uR2, p, shine)
             + ring(uR3, p, shine) + ring(uR4, p, shine) + ring(uR5, p, shine);

  // the picture is marked along its bottom edge, so it is read the right way up on every phone
  float edge = 1. - uMark * .5;
  float upright = step(.5, texture(uScene, vec2(.5, edge)).r - texture(uScene, vec2(.5, edge)).g);

  float far = smoothstep(0., .22, d);
  vec2 bend = vec2(slope.x * (1.2 + 7. * d), slope.y * (1.4 + 15. * d)) * far + touch * vec2(7., 9.);
  vec3 mirror = vec3(0.);
  float spread = 1. + 9. * d * breeze;
  for (int i = 0; i < 4; i++) {
    float k = (float(i) - 1.5) * .5;
    float y = p.y * 1.18 + bend.y + k * spread;
    float v = (1. - clamp(y / uStrip, .004, .996)) * (1. - uMark);
    float x = clamp((p.x + bend.x + k * slope.x * 3.) / uSize.x, .002, .998);
    mirror += texture(uScene, vec2(x, mix(1. - v, v, upright))).rgb;
  }
  mirror *= .25;

  // looking down into it near the shore, across it far away
  float glance = mix(.90, .50, smoothstep(0., 1., d)) - slope.y * .05;
  vec3 c = mix(uDeep.rgb, mirror, clamp(glance, 0., 1.));
  // the backs and the faces of the wavelets
  c += (uMist.rgb * .55 + .03) * clamp(slope.y * .10 * far, -.045, .06) * (.45 + .55 * uDay + .4 * uMist.a);

  // the path of light
  if (uLight.a > .001) {
    float wide = uSize.x * (.016 + .10 * d);
    float off = (p.x - uLightX + slope.x * (4. + 16. * d)) / wide;
    float path = exp(-off * off * .9);
    float near = exp(-off * off * .16) * .22;
    float spark = noise(vec2(w.x * 6.5, w.y * 5.2) + vec2(t * .7, t * 1.1));
    spark = smoothstep(.54, .86, spark * .72 + (slope.y * .5 + .5) * .42);
    float fade = 1. - .45 * d;
    c += uLight.rgb * uLight.a * fade * (path * (.20 + 1.15 * spark) + near * (.25 + .75 * spark));
  }

  // rings catch the light on their crests
  c += (uMist.rgb * .8 + uLight.rgb * uLight.a * .3 + .05) * shine * .34;

  // haze lies on the far water, and a fine bright line where it meets the land
  c = mix(c, uMist.rgb, uMist.a * exp(-p.y / (uSize.y * .16)) * .55);
  c += uMist.rgb * (.10 + .14 * uDay) * exp(-p.y * p.y * .5);
  // the near shore shades the water before it
  c *= 1. - .30 * smoothstep(.72, 1., d);

  c += (hash(p * 3.1 + fract(t)) - .5) * 1.6 / 255.;
  fragColor = vec4(clamp(c, 0., 1.), 1.);
}
