// The gatefire in a jump gate (GateWindow): the far side seen through a hole
// with a burning edge. The hole shrinks as the fuel does, tears and shakes
// when the gate gutters, and shuts to a rim of coals when it is spent.
#include fragment
#include math
#include draw_block
#include scene_depth

#define time (drawUser[0].x)
#define seed (drawUser[0].y)
#define fuel (drawUser[0].z)    // 0 to 1
#define reach (drawUser[0].w)   // the sphere it all lies in, in openings
#define origin (drawUser[1].xyz)
#define size (drawUser[1].w)    // the opening's radius
#define across (drawUser[3].xyz)
#define upward (drawUser[4].xyz)
#define hexagon (drawUser[4].w)
#define opened (drawUser[5].x)  // 0 shut, 1 open
#define torn (drawUser[5].y)    // 0 steady, 1 guttering
#define spent (drawUser[5].z)   // the coals: 0 out, 1 glowing

const int STEPS = 32;
const float DEEP = 0.24;        // half the depth of what burns
const vec3 WHITE = vec3(1.00, 0.95, 0.86);
const vec3 GOLD = vec3(1.00, 0.72, 0.40);
const vec3 COAL = vec3(1.00, 0.30, 0.08);

float hash13(vec3 p) {
  p = fract(p * 0.1031);
  p += dot(p, p.zyx + 31.32);
  return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
  vec3 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x),
        mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
    mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x),
        mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
  return vnoise(p) * 0.55 + vnoise(p * 2.1 + 7.0) * 0.28 + vnoise(p * 4.3 + 19.0) * 0.17;
}

// How far out a place in the opening is: 1 at its edge
float outness(vec2 q) {
  vec2 e = abs(q);
  return hexagon > 0.5 ? max(e.y, e.x * 0.8660254 + e.y * 0.5) : length(q);
}

vec2 heading(float a) { return vec2(cos(a), sin(a)); }

// Where the hole ends, that way
float holeAt(float a) {
  float steady = mix(0.60, 0.90, clamp((fuel - 0.3) / 0.7, 0.0, 1.0));
  float shaken = mix(0.30, 0.40, clamp(fuel / 0.3, 0.0, 1.0)) * (0.93 + 0.14 * vnoise(vec3(time * 2.3, 1.0, seed)));
  vec2 d = heading(a);
  float jag = (vnoise(vec3(d * 2.6, time * 1.3 + seed)) - 0.5) * 0.75 + (vnoise(vec3(d * 7.0, time * 3.1)) - 0.5) * 0.35;
  return mix(steady, shaken * (1.0 + jag), torn) * opened;
}

// The burning edge of the hole
vec3 edge(vec3 p, float r, float a, float hole) {
  vec2 d = heading(a);
  float thin = exp(-pow(p.z / 0.05, 2.0));
  vec3 c = vec3(0.0);
  if (torn < 0.99) {
    float n = fbm(vec3(d * 4.0, r * 3.0 - time * 0.3) + seed);
    float e = (r - hole) / 0.09;
    float fire = exp(-pow(e + (n - 0.5) * 1.2, 2.0) * 1.6);
    float mist = smoothstep(hole, 1.0, r) * step(r, 1.0) * pow(n, 2.5) * 1.6;
    c += (WHITE * fire * 5.0 + vec3(0.83, 0.69, 0.61) * mist) * thin * (1.0 - torn);
  }
  if (torn > 0.01) {
    float n = fbm(vec3(d * 5.0, r * 4.0 - time * 1.6) + seed);
    float lit = smoothstep(0.40, 0.58, vnoise(vec3(d * 1.7, time * 0.9 + seed)));
    float e = (r - hole) / (r > hole ? 0.05 + 0.60 * lit * n * n : 0.05);
    vec3 col = mix(COAL, mix(GOLD, WHITE, lit), 0.25 + 0.75 * lit);
    c += col * exp(-e * e) * thin * mix(0.35, 5.5, lit) * (0.35 + 1.3 * n) * torn;
  }
  return c * smoothstep(0.0, 0.3, opened);
}

vec3 coals(vec3 p, float r, float a) {
  float glow = vnoise(vec3(heading(a) * 9.0, time * 0.12 + seed));
  float at = exp(-pow((r - 0.99) / 0.035, 2.0)) * exp(-pow(p.z / 0.09, 2.0));
  return COAL * at * smoothstep(0.35, 0.8, glow) * (5.0 + 3.0 * sin(time * 1.7 + a * 5.0));
}

vec3 sparks(vec3 p, float r) {
  vec3 q = p * 7.0;
  q.z -= time * 0.35;
  vec3 c = floor(q);
  float h = hash13(c + seed);
  if (h < 0.86 || r > 0.95) return vec3(0.0);
  vec3 o = fract(q) - 0.5 - (vec3(hash13(c + 3.0), hash13(c + 5.0), hash13(c + 9.0)) - 0.5) * 0.6;
  return mix(COAL, GOLD, h * 6.0 - 5.0) * exp(-dot(o, o) * 260.0) * 14.0 * exp(-abs(p.z) * 6.0);
}

// Now and then a tongue of fire tears in from the coals and fails, never
// twice in one place
vec3 licks(vec2 q, float r) {
  if (r > 1.02) return vec3(0.0);
  float a = atan(q.y, q.x);
  vec3 c = vec3(0.0);
  for (int i = 0; i < 4; i++) {
    float k = float(i);
    float turn = time / (2.3 + k * 0.55) + k * 0.37;
    float n = floor(turn), u = fract(turn);
    float len = (0.45 + 0.45 * hash13(vec3(n, k, 7.0))) * smoothstep(0.0, 0.28, u) * (1.0 - smoothstep(0.55, 0.95, u));
    float tip = 1.0 - len;
    if (len < 0.02 || r < tip - 0.12) continue;
    float from = hash13(vec3(n, k, seed)) * 6.2831853 - 3.1415927;
    float off = mod(a - from + 3.1415927, 6.2831853) - 3.1415927;
    float up = clamp((r - tip) / len, 0.0, 1.0);
    float x = off * max(r, 0.12)
      + (vnoise(vec3(r * 6.0 + time * 0.5, n * 3.0, k * 5.0)) - 0.5) * 0.26 * (1.0 - up * 0.6)
      + (vnoise(vec3(r * 17.0 - time * 1.4, n * 7.0, k * 3.0)) - 0.5) * 0.10;
    float wide = 0.008 + 0.075 * up * up;
    vec3 fire = mix(GOLD, WHITE, 0.4 + 0.6 * up) * exp(-pow(x / wide, 2.0)) * 3.6
      + mix(COAL, GOLD, 0.35) * exp(-abs(x) / (0.03 + 0.05 * up)) * 0.75;
    c += fire * smoothstep(tip - 0.03, tip + 0.05, r) * (0.7 + 0.5 * vnoise(vec3(r * 5.0 + time * 6.0, n, k)))
      * smoothstep(1.03, 0.97, r);
  }
  return c;
}

// The far side: depths of cloud and stars, turning slowly
vec3 beyond(vec2 q, vec3 rd) {
  vec3 c = vec3(0.0);
  vec2 slope = rd.xy / max(abs(rd.z), 0.15);
  for (int i = 1; i <= 5; i++) {
    float k = float(i), deep = k * 0.7;
    vec2 s = q + slope * deep;
    float turn = length(s) * 0.6 - time * 0.05 * k;
    s = mat2(cos(turn), -sin(turn), sin(turn), cos(turn)) * s;
    float n = fbm(vec3(s * 1.3, deep + time * 0.06) + seed);
    c += mix(vec3(0.05, 0.12, 0.42), vec3(0.42, 0.16, 0.50), n) * pow(n, 4.5) * 2.2 / k;
    vec2 cell = floor(s * 9.0), f = fract(s * 9.0) - 0.5;
    c += vec3(0.8, 0.88, 1.0) * step(0.94, hash13(vec3(cell, k))) * exp(-dot(f, f) * 90.0) * 1.6 / k;
  }
  return c;
}

void main() {
  vec3 z = cross(across, upward);
  vec3 look = normalize(pos - eye), away = (eye - origin) / size;
  vec3 rd = vec3(dot(look, across), dot(look, upward), dot(look, z));
  vec3 ro = vec3(dot(away, across), dot(away, upward), dot(away, z));
  float far = readSceneDepthWorld() / size;
  float mid = -dot(ro, rd);
  float miss2 = dot(ro, ro) - mid * mid;
  if (miss2 > reach * reach) discard;
  float halfway = sqrt(reach * reach - miss2);
  // Only the slab it burns in
  float dz = abs(rd.z) < 1e-4 ? 1e-4 : rd.z;
  vec2 slab = (vec2(-DEEP, DEEP) - ro.z) / dz;
  float from = max(max(mid - halfway, 0.0), min(slab.x, slab.y));
  float to = min(min(mid + halfway, far), max(slab.x, slab.y));
  if (to <= from) discard;
  float span = (to - from) / float(STEPS);
  float jitter = hash13(vec3(gl_FragCoord.xy, fract(time) * 61.0));
  vec3 c = vec3(0.0);
  for (int i = 0; i < STEPS; i++) {
    vec3 p = ro + rd * (from + (float(i) + jitter) * span);
    float r = outness(p.xy), a = atan(p.y, p.x);
    if (opened > 0.01) c += edge(p, r, a, holeAt(a));
    if (spent > 0.01) c += (coals(p, r, a) * 3.4 + sparks(p, r) * 1.5) * spent;
  }
  c *= span * 2.6;
  float plane = -ro.z / dz;
  if (plane > 0.0 && plane < far) {
    vec2 q = ro.xy + rd.xy * plane;
    float r = outness(q);
    if (spent > 0.01) c += licks(q, r) * spent;
    float hole = holeAt(atan(q.y, q.x));
    if (opened > 0.01 && r < hole) c += beyond(q, rd) * smoothstep(hole, hole * 0.75, r) * mix(1.35, 0.9, torn);
  }
  // (bright, and never a flat white patch)
  c = c / (1.0 + 0.22 * max(c.r, max(c.g, c.b))) * 1.7;
  if (max(c.r, max(c.g, c.b)) < 0.002) discard;
  outColor = vec4(c, 1.0);
}
