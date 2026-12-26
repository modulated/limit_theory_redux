#include fragment
#include station_scene

/* The exchange well of a trade hub: galleries round a lit core, lifts running
   on it and couriers circling, the view sinking and rising. */

const float STEP = 0.8;
const float GLOW = 0.03;
const float HAZE = 0.012;
const float REACH = 200.0;
const float SKY_HAZE = 0.4;
const float EXPOSURE = 1.1;

void stage(out vec3 from, out vec3 to, out float zoom) {
  float y = -13.0 * thereAndBack(170.0);
  float a = clock * 0.018;
  from = vec3(15.0 * sin(a), 14.0 + y, -15.0 * cos(a));
  to = vec3(-9.0 * sin(a), -16.0 + y, 9.0 * cos(a));
  zoom = 1.05;
}

/* Couriers on their way round the core, each level its own way. */
vec3 courier(vec3 p, float i) {
  float a = (i == 1.0 ? -0.13 : 0.1) * clock + i * 2.4;
  vec2 at = vec2(cos(a), sin(a));
  vec2 way = vec2(-at.y, at.x) * (i == 1.0 ? -1.0 : 1.0);
  return headed(p - vec3(at.x * 9.5, -2.5 - 10.0 * i, at.y * 9.5), way);
}

vec2 solids(vec3 p) {
  float r = length(p.xz), a = atan(p.z, p.x);
  float w = 20.0 - r;
  vec2 d = vec2(w, 1.0);
  float y = every(p.y, 5.0);
  float b = max(box2(vec2(r - 18.6, y), vec2(1.9, 0.25)), p.y - 12.0);
  d = nearer(d, vec2(b, 2.0));
  float ra = length(vec2(r - 16.8, y - 1.15)) - 0.06;
  ra = max(ra, p.y - 13.0);
  float s = mod(a + PI / 24.0, PI / 12.0) - PI / 24.0;
  ra = min(ra, max(max(abs(s * r) - 0.05, abs(r - 16.8) - 0.05), abs(y - 0.7) - 0.5));
  d = nearer(d, vec2(ra, 3.0));
  float s2 = mod(a + PI / 8.0, PI / 4.0) - PI / 8.0;
  d = nearer(d, vec2(max(max(abs(s2 * r) - 0.6, abs(r - 18.8) - 0.8), p.y - 40.0), 3.0));
  float c = max(r - 1.1, abs(p.y + 6.0) - 28.0);
  c = min(c, max(abs(r - 1.7) - 0.12, abs(every(p.y, 3.0)) - 0.35));
  d = nearer(d, vec2(c, 4.0));
  for (int i = 0; i < 4; i++) {
    float k = float(i) * PI / 2.0 + 0.4;
    vec3 q = p;
    q.xz *= turn(k);
    q.y += 10.0 + float(i) * 5.0;
    float br = box(q - vec3(9.0, 0.0, 0.0), vec3(9.0, 0.2, 0.8));
    d = nearer(d, vec2(br, 2.0));
  }
  /* The lifts */
  for (int i = 0; i < 3; i++) {
    float k = float(i);
    vec3 q = p;
    q.xz *= turn(k * 2.1 + 0.6);
    float lift =
        box(q - vec3(2.7, -8.0 + 15.0 * sin(clock * (0.11 + 0.03 * k) + k * 2.0), 0.0), vec3(0.6, 0.9, 0.6)) - 0.1;
    d = nearer(d, vec2(lift, 3.0));
    d = nearer(d, vec2(shuttle(courier(p, k) * 1.25) / 1.25, 2.0));
  }
  return nearer(d, vec2(p.y + 40.0, 1.0));
}

#include station_shade

vec4 glow(vec3 p) {
  float r = length(p.xz), a = atan(p.z, p.x), y = every(p.y - 3.9, 5.0);
  float s = mod(a + PI / 16.0, PI / 8.0) - PI / 16.0;
  float d = length(vec3(s * r, y, r - 17.6));
  float c = max(abs(r - 1.5), max(abs(every(p.y, 3.0)) - 0.3, 0.0));
  vec4 g = vec4(vec3(1.0, 0.64, 0.32) * 0.7, d);
  g = brighter(g, vec4(vec3(0.45, 0.75, 1.0) * 0.55, c));
  for (int i = 0; i < 3; i++) g = brighter(g, vec4(BURN * 1.6, shuttleFire(courier(p, float(i)) * 1.25)));
  return g;
}

vec3 sky(vec3 rd) { return vec3(0.05); }

vec3 haze(vec3 rd, vec3 p) {
  return mix(vec3(0.05, 0.055, 0.07), vec3(0.10, 0.12, 0.16), smoothstep(-0.2, -1.0, rd.y));
}

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  vec3 k = plate(p, n, 1.6);
  float r = length(p.xz), a = atan(p.z, p.x);
  vec3 al = vec3(0.17, 0.165, 0.17) * (0.6 + 0.6 * k.x);
  if (m == 3.0) al = vec3(0.25, 0.19, 0.12);
  if (m == 4.0) al = vec3(0.1, 0.12, 0.15);
  float y = round((p.y - 3.9) / 5.0) * 5.0 + 3.9;
  float aa = round(a / (PI / 8.0)) * PI / 8.0;
  vec3 l = vec3(0.03, 0.035, 0.045);
  for (int i = 0; i < 2; i++)
    l += lamp(p, n, vec3(cos(aa) * 17.6, y - 5.0 * float(i), sin(aa) * 17.6), vec3(1.0, 0.62, 0.32) * 0.9, 2.0);
  l += lamp(p, n, vec3(p.x * 0.08, p.y, p.z * 0.08), vec3(0.45, 0.7, 1.0) * 0.5, 6.0);
  vec3 c = al * l * mix(0.35, 1.0, openness(p, n));
  if (m == 1.0 && n.y < 0.5)
    c += windows(vec2(a * 20.0 / 1.5, p.y / 2.5), 0.42, 3.0) *
         mix(vec3(1.0, 0.6, 0.28), vec3(0.5, 0.75, 1.0), step(0.8, hash2(floor(vec2(a * 13.3, p.y / 2.5))))) * 0.6;
  if (m == 4.0) {
    vec2 u = vec2(a * 3.0, p.y * 2.2 + clock * 0.35);
    c += step(0.55, hash2(floor(u * vec2(4.0, 1.0)))) * step(0.3, fract(u.y)) * vec3(0.35, 0.7, 1.0) * 0.55;
  }
  return c;
}

#include station_march
