/* --- Here Lies Magic <3 --------------------------------------------------- */

#include fragment
#include color
#include math
#include noise

#define ENABLE_HORIZON 0

#group 2
layout(std140) uniform Params {
    vec4 genLook;   // face data written by TexGen.Cube (must stay the first three members)
    vec4 genUp;
    vec4 genSize;   // x = face size in pixels
    vec3 color;
    float roughness;
    float seed;
    float graded;         // 0: the raw gas alone (the probe), 1: graded
    float uneven;         // 0..1: how uneven the light behind the gas is
    float meanBrightness; // see nebula_grade
    float maxBrightness;
    float shaped;         // 1: the gas fills great clouds (nebula_shapes), 0: the whole sky
    float dust;           // how much dust is in front of those
    vec3 colorCore;       // its colours (linear): where it is hottest, most of it, its thin edge
    vec3 colorBody;
    vec3 colorEdge;
    vec3 colorWarm;       // and two more that parts of it turn to
    vec3 colorCool;
    vec4 knotA;           // a cloud. xyz: the way to it, w: how wide it is (radians; 0: none)
    vec4 knotB;
    vec4 knotC;
    vec4 knotD;
    vec4 shapeA;          // x: 0 an arc, 1 a butterfly, 2 a cavern, y: how it is turned, z: an arc's radius, w: half its length (in cloud widths)
    vec4 shapeB;
    vec4 shapeC;
    vec4 shapeD;
};
#group 3
uniform sampler1D lutR;
uniform sampler1D lutG;
uniform sampler1D lutB;
uniform sampler2D statsTex; // precomputed 1x1 (mean, stddev) from gen/nebula_stats

#include texcube
#include nebula_grade
#include nebula_shapes

/* Parts of the sky turn to other colours: whole regions, and threads within
   them. Only the hue changes, never how bright it is. */
vec3 varied(vec3 c, vec3 dir) {
  float l = lum(c);
  if (l <= 1e-5) return c;
  vec3 p = dir * 0.95 + 0.61 * seed;
  p += 0.45 * vec3(billow(p * 1.4, 3), billow(p.yzx * 1.4 + 19.0, 3), billow(p.zxy * 1.4 + 43.0, 3));
  float fine = 0.22 * billow(p * 4.0 + 3.0, 5);
  float warm = smoothstep(-0.10, 0.36, billow(p + 57.0, 2) + fine);
  float cool = smoothstep(-0.10, 0.36, billow(p.zxy + 91.0, 2) - fine);
  vec3 w = pow(colorWarm, vec3(1.0 / 2.2)), k = pow(colorCool, vec3(1.0 / 2.2));
  vec3 hue = mix(c / l, w / lum(w), 0.80 * warm);
  hue = mix(hue, k / lum(k), 0.80 * cool * (1.0 - 0.6 * warm));
  return l * hue / lum(hue);
}

/* The gas in its three colours: by how bright it is, and wandering a little
   from place to place, so no two parts are quite the same. */
vec3 coloured(vec3 c, vec3 dir) {
  float l = lum(c);
  if (l <= 1e-5) return c;
  float place = l / maxBrightness + 0.45 * billow(dir * 1.7 + seed, 3);
  vec3 tint = mix(colorEdge, colorBody, smoothstep(0.02, 0.38, place));
  tint = pow(mix(tint, colorCore, smoothstep(0.50, 1.15, place)), vec3(1.0 / 2.2));
  return l * mix(c / l, tint / lum(tint), 0.85);
}

const float kScale      = 0.040;
const float kSamples    = 128.00;
const int kIterations   = 30;

const float kBrightConstant = 0.060;
const float kBrightCell     = 0.004;

/* Thanks Kali! :) Kaliset 4D extension with noise injection & warping. */
float magic(vec3 p) {
  vec4 z = vec4(vec3(0.53) + p, 0.0);
  float a = 0.0, l = 0.0, tw = 0.0, w = 1.0;
  vec4 c = vec4(0.5, 0.55, 0.45, 0.6);
  for (int i = 0; i < kIterations; ++i) {
    float m = dot(z, z);
    z = abs(z) / m - c;
    z += 0.02 * log(1.e-10 + noise4(float(i) + seed));
    z += 0.25 * sin(z);
    a += w * exp(-2.0 * pow2(l - m));
    tw += w;
    if (i > 3) w *= roughness;
    l = m;
    c = c.yzwx;
  }
  return 0.5 + 0.5 * min(cos(30.0 * a / tw), sin(40.0 * a / tw));
}

/* The light behind the gas. Uneven: where the gas itself is smooth, this is
   what gives it a gradient and faint cloud, not one flat tone. */
float bgDensity(vec3 p) {
  float even = kBrightConstant + kBrightCell * fSmoothNoise(p * 4.0 + seed, 8, 2.0);
  vec3 q = p * 1.6 + seed;
  q += 0.7 * vec3(fSmoothNoise(q + 11.0, 2, 2.0), fSmoothNoise(q + 37.0, 2, 2.0), fSmoothNoise(q + 71.0, 2, 2.0));
  float broad = fSmoothNoise(q, 3, 2.0) - 0.5;
  float cloud = fSmoothNoise(q * 2.6 + 5.0, 8, 1.9) - 0.5;
  return even * exp(uneven * (2.4 * broad + 1.7 * cloud));
}

vec4 generate(vec3 dir) {
  vec3 toward = dir;
  float stretch = 1.0 + exp(-8.0 * abs(dir.y));
  vec3 bg = vec3(bgDensity(dir));
  #if ENABLE_HORIZON
    bg *= stretch;
  #endif
  float opacity = 1.0;
  float w = 1.0 / float(kSamples);

  /* Absorption: what the gas does to the light behind it along this ray. Near
     its bright filaments it emits, so it can multiply the light many times. */
  vec3 through = vec3(1.0);
  {
    vec3 cEmit = color;
    dir *= kScale;
    #if ENABLE_HORIZON
      dir *= stretch;
    #endif
    for (float i = 0.0; i < kSamples; ++i) {
      vec3 p = dir * i * w;
      float t = magic(p);
      t = exp(-t * t);
      vec3 wave = vec3(
        texture(lutR, t).x,
        texture(lutG, t).x,
        texture(lutB, t).x);
      wave *= sqrt(wave);

      const float k = 6.0;
      const float q = 1.2;
      vec3 vs = exp(-q * wave * t);
      vs -= 1.25 *         exp(-pow( 8.0 * abs(t - 0.90), 0.75));
      vs += 0.50 * cEmit * exp(-pow(10.0 * abs(t - 0.90), 0.50));
      through *= exp(-k * w * vs);
      opacity *= exp(-k * w * avg(vs));
    }
  }

  vec3 c = min(bg * through, vec3(64.0));
  if (graded > 0.5) {
    c = nebulaGrade(c, texture(statsTex, vec2(0.5)).xy, meanBrightness, maxBrightness);
    float weave = lum(c) / meanBrightness;
    c = coloured(c, toward);
    if (shaped > 0.5) {
      vec3 light = vec3(0.0), past = vec3(1.0);
      addCloud(light, past, toward, knotD, shapeD, 4.0);
      addCloud(light, past, toward, knotC, shapeC, 3.0);
      addCloud(light, past, toward, knotB, shapeB, 2.0);
      addCloud(light, past, toward, knotA, shapeA, 1.0);
      /* The clouds are made of the gas: its filaments and gaps run through
         them, and a little of it is left about them. */
      light *= clamp(0.30 + 0.85 * weave, 0.30, 2.6);
      vec3 cloud = pow(light, vec3(1.0 / 2.2));
      float l = lum(cloud);
      cloud *= 1.45 * maxBrightness / (l + 0.62);
      c = cloud + 0.28 * c * lum(past);
      opacity = mix(1.0, opacity, 0.3) * lum(past);
    }
    c = varied(c, toward);
  }
  /* What gets through dims the stars behind (starbg). */
  return vec4(c, min(opacity, 1.0));
}

void main() {
  vec3 dir = cubeMapDir(uv);
  outColor = generate(dir);
}
