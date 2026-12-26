#ifndef include_station_scene
#define include_station_scene

#include math

/* What the views inside the stations (`UI/StationScene.lua`) are built from:
   noise, the distances to simple solids, lights, plating, and the sky seen
   through the openings.

   A scene is a file in `fragment/station`: it includes this, gives its
   constants, its camera (`stage`), its solids (`solids`: the distance and
   what it is made of), includes `station_shade`, gives its lights (`glow`:
   colour and distance), `sky`, `haze` and `surface`, and ends by including
   `station_march`, which looks along every pixel's ray.

   Lengths are metres or so; z runs away from the viewer, y up. */

#group 2
layout(std140) uniform Params {
  vec4 view; /* width and height drawn, seconds on the clock */
};

#define clock view.z

float hash1(float n) { return fract(sin(n * 127.1) * 43758.5453); }

float hash2(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float hash3(vec3 p) {
  p = fract(p * 0.3183099 + 0.1);
  p *= 17.0;
  return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
  vec3 i = floor(x);
  vec3 f = fract(x);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(mix(hash3(i), hash3(i + vec3(1.0, 0.0, 0.0)), f.x),
                 mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
             mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x),
                 mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

float fbm3(vec3 p) {
  float a = 0.5;
  float sum = 0.0;
  for (int i = 0; i < 4; i++) {
    sum += a * noise3(p);
    p = p * 2.03 + 1.7;
    a *= 0.5;
  }
  return sum + 0.016;
}

/* Turned by `a` radians. */
mat2 turn(float a) {
  float c = cos(a);
  float s = sin(a);
  return mat2(c, -s, s, c);
}

/* Repeated every `c`, for ever or from the `a`th copy to the `b`th. */
float every(float x, float c) { return x - c * round(x / c); }
float everyIn(float x, float c, float a, float b) { return x - c * clamp(round(x / c), a, b); }

/* A slow way there and back again: 0 to 1 to 0, once in `period` seconds. */
float thereAndBack(float period) { return 0.5 - 0.5 * cos(clock * 6.2831853 / period); }

/* How far along a run from `a` to `b` something is that sets out every
   `period` seconds, `offset` (0..1) into its way as the clock starts. */
float run(float a, float b, float period, float offset) { return mix(a, b, fract(clock / period + offset)); }

/* A lamp that is on for `share` of every `period` seconds. */
float blink(float period, float share, float offset) {
  float t = fract(clock / period + offset);
  return smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(share, share + 0.06, t));
}

/* An unsteady flame or arc: about 1, never twice the same. */
float flicker(float speed, float offset) {
  return 0.72 + 0.56 * noise3(vec3(clock * speed, offset * 7.3, 0.5));
}

/* Distances to solids */

float box(vec3 p, vec3 b) {
  vec3 q = abs(p) - b;
  return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float box2(vec2 p, vec2 b) {
  vec2 q = abs(p) - b;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
}

/* A drum `r` in radius standing `halfHigh` above and below its middle. */
float drum(vec2 across, float up, float r, float halfHigh) {
  vec2 d = vec2(length(across) - r, abs(up) - halfHigh);
  return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float rod(vec3 p, vec3 a, vec3 b, float r) {
  vec3 q = p - a;
  vec3 c = b - a;
  return length(q - c * clamp(dot(q, c) / dot(c, c), 0.0, 1.0)) - r;
}

/* The nearer of two (distance, material). */
vec2 nearer(vec2 a, vec2 b) {
  if (a.x < b.x) return a;
  return b;
}

/* Seen from something on the move: its nose, toward `way` (x, z), along +z. */
vec3 headed(vec3 q, vec2 way) { return vec3(q.x * way.y - q.z * way.x, q.y, dot(q.xz, way)); }

/* A small working ship, its nose along +z, some seven long. */
float shuttle(vec3 p) {
  float near = length(p) - 5.0;
  if (near > 1.5) return near;
  float d = box(p, vec3(0.85, 0.55, 2.2)) - 0.25;
  d = min(d, box(p - vec3(0.0, 0.65, 0.9), vec3(0.5, 0.25, 0.8)) - 0.15);
  d = min(d, box(vec3(abs(p.x) - 1.7, p.y + 0.1, p.z + 1.1), vec3(0.85, 0.1, 0.9)) - 0.05);
  return min(d, drum(vec2(abs(p.x) - 2.4, p.y + 0.1), p.z + 1.1, 0.42, 1.4));
}

/* Its two engines, burning: the distance to the nearer. */
float shuttleFire(vec3 p) { return length(vec3(abs(p.x) - 2.4, p.y + 0.1, max(0.0, -(p.z + 2.6)) * 0.45 + max(0.0, p.z + 2.6))); }

/* Light */

/* The nearer of two lights (colour, distance). */
vec4 brighter(vec4 a, vec4 b) {
  if (b.w < a.w) return b;
  return a;
}

/* A welder's arc: on for a while, off for a while, never steady. */
float arc(float which) { return 0.04 + blink(6.0 + which * 1.7, 0.62, which * 0.31) * flicker(26.0, which); }

const vec3 ARC = vec3(0.55, 0.8, 1.0);
const vec3 BURN = vec3(0.6, 0.8, 1.0);
const vec3 TAIL = vec3(1.0, 0.42, 0.22);

/* What a lamp at `l`, `r` in reach, throws on a surface. */
vec3 lamp(vec3 p, vec3 n, vec3 l, vec3 color, float r) {
  vec3 d = l - p;
  float q = dot(d, d);
  return color * max(dot(n, d) / sqrt(q) * 0.8 + 0.2, 0.0) * r * r / (r * r * 0.15 + q);
}

/* Lit windows, `density` of them with someone home. */
float windows(vec2 u, float density, float seed) {
  vec2 f = fract(u);
  vec2 g = floor(u);
  return step(1.0 - density, hash2(g + seed)) * step(0.18, f.x) * step(f.x, 0.82) * step(0.28, f.y) * step(f.y, 0.72)
    * (0.4 + 0.6 * hash2(g * 1.7 + seed));
}

/* Plating on any face: its tone, its seams, a number for the plate. */
vec3 plate(vec3 p, vec3 n, float size) {
  vec3 a = abs(n);
  vec2 u = p.xy;
  if (a.x > a.y && a.x > a.z) u = p.zy;
  else if (a.y > a.z) u = p.xz;
  u /= size;
  float row = floor(u.y);
  u.x = u.x * 0.38 + hash1(floor(row / 3.0)) * 3.0;
  vec2 g = vec2(floor(u.x), row);
  vec2 f = fract(u);
  float edge = min(min(f.x, 1.0 - f.x) * 2.0, min(f.y, 1.0 - f.y));
  return vec3(hash2(g + 3.0), smoothstep(-0.06, 0.04, edge), hash2(g + 9.0));
}

/* A string of bulbs from `a` to `b`, `n` of them, hanging `sag` low: the
   distance to the nearest and which it is. */
vec2 bulbs(vec3 p, vec3 a, vec3 b, float n, float sag) {
  vec3 c = b - a;
  float k = clamp(dot(p - a, c) / dot(c, c), 0.0, 1.0);
  k = (floor(k * n) + 0.5) / n;
  vec3 q = a + c * k;
  q.y -= 4.0 * k * (1.0 - k) * sag;
  return vec2(length(p - q), floor(k * n));
}

/* The sky outside */

vec3 stars(vec3 d) {
  vec3 c = vec3(0.0);
  for (int i = 0; i < 3; i++) {
    vec3 q = d * (90.0 + 80.0 * float(i));
    float h = hash3(floor(q) + float(i) * 7.0);
    float r = length(fract(q) - 0.5);
    c += step(0.985, h) * smoothstep(0.22, 0.0, r) * mix(vec3(1.0, 0.8, 0.6), vec3(0.7, 0.85, 1.0), fract(h * 917.0))
      * (h - 0.985) * 60.0;
  }
  return c;
}

vec3 clouds(vec3 d, vec3 a, vec3 b) {
  float f = fbm3(d * 2.2 + 3.0);
  float g = fbm3(d * 4.5 + f * 2.0);
  return (a * pow(f, 3.0) * 1.6 + b * pow(g * f, 2.0) * 2.5) * 0.45;
}

/* A planet far off toward `c`, `r` radians across half: its colour and how
   much of the sky it covers. `banded` for a gas giant. */
vec4 planet(vec3 rd, vec3 c, float r, vec3 sun, vec3 a, vec3 b, float banded) {
  c = normalize(c);
  float k = dot(rd, c);
  float s = sqrt(max(1.0 - k * k, 0.0));
  if (k < 0.0 || s > r * 1.12) return vec4(0.0);
  float z = sqrt(max(r * r - s * s, 0.0));
  vec3 n = normalize(rd - c * k - c * z);
  float t = 0.0;
  if (banded > 0.0) t = fbm3(vec3(n.y * 9.0 + fbm3(n * 3.0) * 1.5, 1.0, 2.0));
  else t = fbm3(n * 4.0 + fbm3(n * 9.0));
  float l = max(dot(n, sun), 0.0);
  vec3 col = mix(a, b, t) * pow(l, 0.8);
  float rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
  col += a * rim * l * 1.2;
  float inside = smoothstep(r, r * 0.992, s);
  vec3 air = a * exp(-max(s - r, 0.0) / r * 28.0) * smoothstep(-0.1, 0.7, dot(normalize(rd - c * k), sun)) * 0.8;
  return vec4(mix(air, col, inside), inside);
}

#endif
