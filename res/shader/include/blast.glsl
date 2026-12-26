// What the death blasts share (effect/blast_*.glsl): their inputs, noise, fire
// and the things they are made of. A blast is worked out in its own frame: x to
// the bow, y up, z to the side, one unit its size. Each `effect/blast_*.glsl`
// includes this, then says what is in it (`hole`, `volume`, `sheen`), then
// includes blast_march, which draws it.
//
// Draw block (drawUser), shared with vertex/billboard/explosion_draw.glsl:
//   [0] = (age, seed, life, reach: how far out anything of it is, in sizes)
//   [1] = (camera-relative centre, size)   [2] = (camera's up, march steps)
//   [3] = (to the bow, the hull's half-length in sizes)
//   [4] = (up, a value of the kind's own)  [5] = (tint, -)
#include fragment
#include math
#include draw_block
#include scene_depth

// 32^3 of random values, slot 1 (the depth is slot 0)
#group 3
uniform sampler3D blastNoise;

#define AGE (drawUser[0].x)
#define SEED (drawUser[0].y)
#define LIFE (drawUser[0].z)
#define REACH (drawUser[0].w)
#define CENTRE (drawUser[1].xyz)
#define SIZE (drawUser[1].w)
#define STEPS (drawUser[2].w)
#define BOW (drawUser[3].xyz)
#define HULL (drawUser[3].w)
#define TOP (drawUser[4].xyz)
#define EXTRA (drawUser[4].w)
#define TINT (drawUser[5].xyz)

float N(vec3 p) {
  vec3 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return textureLod(blastNoise, (i + f + 0.5) / 32.0, 0.0).r;
}

float turbulence(vec3 p) {
  float a = 0.5, s = 0.0;
  for (int i = 0; i < 4; i++) {
    s += a * N(p);
    p = vec3(p.y * 0.8 + p.z * 0.6, p.z * 0.8 - p.y * 0.6, p.x) * 2.03 + 7.1;
    a *= 0.5;
  }
  return s * 1.066;
}

// Three values in -1..1, the same for the same number
vec3 pick(float p) {
  vec3 q = fract(vec3(p) * vec3(0.1031, 0.1030, 0.0973));
  q += dot(q, q.yzx + 33.33);
  return fract((q.xxy + q.yzz) * q.zyx) * 2.0 - 1.0;
}

vec2 turned(vec2 v, float a) {
  float c = cos(a), s = sin(a);
  return vec2(c * v.x + s * v.y, c * v.y - s * v.x);
}

// 1 at `at`, dying away after it; 0 before
float after(float t, float at, float k) {
  return t < at ? 0.0 : exp(-(t - at) * k);
}

// How hot a flame of heat 0..1.4 looks: soot red, orange, yellow, white
vec3 fire(float h) {
  h = clamp(h, 0.0, 1.4);
  vec3 c = mix(vec3(0.05, 0.006, 0.002), vec3(0.9, 0.13, 0.012), smoothstep(0.05, 0.4, h));
  c = mix(c, vec3(1.5, 0.62, 0.09), smoothstep(0.38, 0.7, h));
  c = mix(c, vec3(2.4, 1.9, 1.15), smoothstep(0.7, 1.0, h));
  return mix(c, vec3(3.4, 3.5, 3.7), smoothstep(1.0, 1.35, h));
}

// A billow of fire at `c`, `t` seconds old: it swells, tears and burns out
// within `span`. `soot` is how much of what is behind it hides.
void billow(vec3 p, vec3 c, float t, float span, float width, float sd, float soot, float heat,
            inout vec3 em, inout float ext) {
  if (t <= 0.0 || t > span) return;
  float u = t / span;
  float R = width * (0.18 + 0.82 * (1.0 - exp(-6.0 * u))) * (1.0 + 0.25 * u);
  vec3 q = (p - c) / R;
  float r = length(q);
  if (r > 1.6) return;
  float n = turbulence(q * (2.3 - 0.6 * u) + sd);
  float n2 = turbulence(q * (5.8 - 2.0 * u) + sd * 3.1 + vec3(0.0, 0.0, u * 0.7));
  float d = 0.95 - r + (n - 0.5) * (2.5 + 1.6 * u) - u * 1.05 + (n2 - 0.5) * (0.8 + 1.4 * u);
  d = smoothstep(0.0, 0.45, d) * (1.0 - smoothstep(0.62, 1.0, u));
  if (d < 0.003) return;
  float h = 1.08 * heat - pow(u, 0.6) * 1.05 + (n2 - 0.5) * 1.9 - (r - 0.3) * 0.45 + (n - 0.5) * 0.9;
  d *= 5.0 / R;
  em += fire(h) * d * (0.16 + 0.62 * max(h, 0.0));
  ext += d * soot * 1.5;
}

// The angle a pixel covers (set by blast_march): nothing is drawn thinner
float gPixel;

// Sparks thrown from `c`, towards `aim` as far as `cone` says (0: every way)
vec3 sparks(vec3 ro, vec3 rd, float tm, vec3 c, float t, float speed, float span, float sd,
            vec3 hot, vec3 cold, vec3 aim, float cone) {
  if (t <= 0.0 || t > span) return vec3(0.0);
  vec3 sum = vec3(0.0);
  int count = int(clamp(STEPS * 0.62, 10.0, 40.0));
  for (int i = 0; i < 40; i++) {
    if (i >= count) break;
    float f = float(i);
    vec3 a = pick(sd * 3.7 + f * 17.31), b = pick(sd * 1.3 + f * 7.77 + 3.0) * 0.5 + 0.5;
    float L = span * (0.35 + 0.65 * b.y);
    if (t > L) continue;
    vec3 dir = normalize(mix(normalize(a + 1e-4), aim, cone));
    float v = speed * (0.3 + 0.9 * b.x * b.x);
    float x = v * (1.0 - exp(-1.5 * t)) / 1.5;
    float trail = min(x, v * exp(-1.5 * t) * 0.07 + 0.01);
    vec3 A = c + dir * (x - trail), S = dir * trail, w = ro - A;
    float bb = dot(rd, S), cc = dot(S, S), d = dot(rd, w), e = dot(S, w);
    float k = clamp((e - bb * d) / max(cc - bb * bb, 1e-7), 0.0, 1.0);
    float q = max(bb * k - d, 0.0);
    if (q > tm) continue;
    vec3 D = ro + rd * q - (A + S * k);
    float W = 0.0032 + 0.003 * b.z, ww = max(W, gPixel * 0.9 * q);
    float g = exp(-dot(D, D) / (ww * ww)) * W / ww;
    float u = t / L;
    // (one going by the eye would be a smear)
    g *= smoothstep(0.1, 0.7, q);
    sum += mix(hot, cold, smoothstep(0.0, 0.75, u)) * g * (0.25 + 0.75 * k) * (1.0 - smoothstep(0.6, 1.0, u));
  }
  return sum * 2.4;
}

// A point of light, dimmed by what stands before it
float star(vec3 ro, vec3 rd, vec3 c, float s, float tm) {
  float d = dot(c - ro, rd);
  vec3 q = ro + rd * d - c;
  float r = length(q);
  float seen = d < 0.0 ? 0.0 : mix(0.35, 1.0, step(d, tm + 0.3));
  return seen * (exp(-r * r / (s * s)) * 3.0 + s * s * 0.35 / (r * r + s * s * 0.35) * exp(-r / (s * 5.0)));
}

// A flash's level streak across the view, as a lens gives
float streak(vec3 ro, vec3 rd, vec3 c, float len, float w) {
  vec3 q = c - ro;
  float z = length(q);
  vec3 f = q / z;
  vec3 camUp = vec3(dot(drawUser[2].xyz, BOW), dot(drawUser[2].xyz, TOP), dot(drawUser[2].xyz, cross(BOW, TOP)));
  vec3 r = normalize(cross(f, camUp)), u = cross(r, f);
  float ahead = dot(rd, f);
  if (ahead < 0.1) return 0.0;
  // (in sizes at its distance, so it shrinks with the blast)
  vec2 d = vec2(dot(rd, r), dot(rd, u)) / ahead * z / 4.0;
  return exp(-abs(d.x) / len) * exp(-d.y * d.y / (w * w * (1.0 - 0.6 * min(abs(d.x) / len / 3.0, 1.0))));
}

// A shock front running out flat, in the plane across `n`
vec3 shockRing(vec3 ro, vec3 rd, float tm, vec3 c, vec3 n, float R, float w, vec3 col, float sd) {
  float dn = dot(rd, n);
  if (abs(dn) < 1e-3) return vec3(0.0);
  float t = dot(c - ro, n) / dn;
  if (t < 0.0 || t > tm) return vec3(0.0);
  vec3 p = ro + rd * t - c;
  float r = length(p);
  vec3 dir = p / max(r, 1e-3);
  float m = turbulence(dir * 4.0 + sd);
  float d = (r - R * (1.0 + (m - 0.5) * 0.10)) / max(w, gPixel * t);
  float b = d > 0.0 ? exp(-d * d * 5.0) : exp(-d * d * 0.25) * 0.38 + exp(-d * d * 4.0) * 0.62;
  return col * b * (0.25 + 1.5 * smoothstep(0.3, 0.75, m)) * mix(1.25, 0.6, abs(dn));
}

// A thin shell of light running out, brightest at its edge
vec3 shockShell(vec3 ro, vec3 rd, float tm, float R, float w, vec3 col) {
  float t = -dot(ro, rd);
  if (t < 0.0) return vec3(0.0);
  float b = sqrt(max(dot(ro, ro) - t * t, 0.0));
  if (b > R * 1.05) return vec3(0.0);
  float m = turbulence((ro + rd * t) / R * 3.0 + R);
  float thick = w / sqrt(abs(R * R - b * b) + w * w), z = sqrt(max(R * R - b * b, 0.0));
  float seen = 0.5 * step(t - z, tm) + 0.5 * step(t + z, tm);
  return col * thick * seen * (0.45 + 1.1 * m) * (1.0 - smoothstep(R * 0.985, R * 1.03, b));
}

// A narrow jet from `c` along `ax`: a bright core, a sheath wound round it
vec3 jet(vec3 ro, vec3 rd, float tm, vec3 c, vec3 ax, float t, float len, float w, vec3 core, vec3 sheath) {
  if (t < 0.0) return vec3(0.0);
  vec3 w0 = ro - c;
  float b = dot(rd, ax), d = dot(rd, w0), e = dot(ax, w0);
  float x = clamp((e - b * d) / max(1.0 - b * b, 1e-4), 0.0, len);
  float q = max(b * x - d, 0.0);
  if (q > tm) return vec3(0.0);
  vec3 D = ro + rd * q - (c + ax * x);
  float r = length(D), W = w * (0.35 + 0.9 * x);
  float knots = 0.35 + 1.3 * pow(N(vec3(x * 5.0 - t * 14.0, 3.0, t * 2.0)), 2.0)
              + 0.5 * exp(-pow(fract(x * 1.1 - t * 1.9) - 0.5, 2.0) * 40.0);
  vec3 g = normalize(cross(ax, vec3(0.3, 0.9, 0.2)));
  float wound = dot(D, g) / W - 0.75 * sin(x * 11.0 - t * 20.0);
  float tip = smoothstep(len, len * 0.86, x) * smoothstep(0.0, 0.05, x);
  float base = 1.0 / (1.0 + x * 0.8);
  return (core * exp(-r * r / (W * W * 0.10)) * 2.2 * knots
        + sheath * (exp(-r * r / (W * W)) * 0.55 * knots + exp(-wound * wound * 9.0) * exp(-r * r / (W * W * 1.5)) * 0.5))
        * tip * base
        + core * exp(-pow((x - len * 0.93) / 0.07, 2.0)) * exp(-r * r / (W * W * 0.25)) * 0.9;
}
