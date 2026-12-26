#include fragment
#include station_scene

/* The surface of a mining outpost: the mast and its dish, turning to listen,
   the lamps along the path, a ship crossing the sky. */

const float STEP = 0.7;
const float GLOW = 0.03;
const float HAZE = 0.0008;
const float REACH = 500.0;
const float SKY_HAZE = 0.0;
const float EXPOSURE = 1.1;

void stage(out vec3 from, out vec3 to, out float zoom) {
  from = vec3(-9.0 + 4.0 * sin(clock * 0.04), 3.4, -14.0 + 4.0 * thereAndBack(110.0));
  to = vec3(2.0, 6.4, 30.0);
  zoom = 1.2;
}

float ground(vec2 p) {
  return -1.5 + 6.4 * (fbm3(vec3(p * 0.06, 2.0)) - 0.5) + 1.2 * (fbm3(vec3(p * 0.25, 5.0)) - 0.5) -
         0.00066 * dot(p, p);
}

/* The path's lamps, each on the ground where it stands (`ground` there). */
vec3 pathLamp(int i) {
  if (i == 0) return vec3(-4.0, -0.20, -6.0);
  if (i == 1) return vec3(-2.4, -1.46, 0.0);
  if (i == 2) return vec3(-0.8, -0.87, 6.0);
  if (i == 3) return vec3(0.8, -0.24, 12.0);
  return vec3(2.4, -0.57, 18.0);
}

vec3 passing(vec3 p) { return headed(p - vec3(run(-120.0, 130.0, 52.0, 0.4), 34.0, 95.0), vec2(1.0, 0.0)) / 1.8; }

vec2 solids(vec3 p) {
  float g = (p.y - ground(p.xz)) * 0.75;
  vec2 d = vec2(g, 1.0);
  vec3 q = p - vec3(5.0, 0.0, 22.0);
  float h = drum(q.xz, q.y - 1.0, 4.2, 2.2) - 0.2;
  h = min(h, drum(q.xz, q.y - 3.8, 3.0, 0.8) - 0.15);
  h = min(h, drum((q - vec3(-8.0, 0.0, 3.0)).xz, q.y - 0.2, 2.4, 1.8) - 0.2);
  h = min(h, rod(q, vec3(-6.0, 0.2, 2.0), vec3(-3.0, 0.2, 1.0), 0.8));
  h = min(h, box(q - vec3(6.6, -0.4, -1.0), vec3(2.0, 1.4, 1.6)) - 0.15);
  d = nearer(d, vec2(h, 2.0));
  float m = max(max(abs(q.x), abs(q.z)) - 0.5 - 0.02 * (18.0 - q.y), abs(q.y - 11.0) - 8.0);
  float lean = 0.5 + 0.02 * (18.0 - q.y);
  float la = length(vec2(abs(q.x) - lean, abs(q.z) - lean)) - 0.07;
  la = min(la, max(m, abs(abs(every(q.y, 1.6)) - abs(every(q.x, 1.6))) - 0.05));
  la = max(la, abs(q.y - 11.0) - 8.0);
  d = nearer(d, vec2(la, 3.0));
  vec3 e = q - vec3(0.0, 14.0, -0.6);
  e.xz *= turn(2.2 + 0.9 * sin(clock * 0.05));
  e.yz *= turn(-0.55);
  float ds = max(abs(length(e - vec3(0.0, 0.0, 4.6)) - 5.6) - 0.07, e.z - 1.7);
  ds = min(ds, rod(e, vec3(0.0, 0.0, -1.0), vec3(0.0, 0.0, 2.8), 0.09));
  d = nearer(d, vec2(ds, 4.0));
  float sp = box(vec3(abs(q.x + 15.0) - 3.0, q.y - 2.2 + 0.5 * (q.z - 8.0), q.z - 8.0), vec3(2.5, 0.08, 2.4));
  sp = min(sp, rod(q, vec3(-15.0, -4.0, 8.0), vec3(-15.0, 2.0, 8.0), 0.15));
  d = nearer(d, vec2(sp * 0.8, 5.0));
  float ln = 1000.0;
  for (int i = 0; i < 5; i++) {
    vec3 at = pathLamp(i);
    ln = min(ln, rod(p, at - vec3(0.0, 1.6, 0.0), at - vec3(0.0, 0.1, 0.0), 0.05));
  }
  d = nearer(d, vec2(shuttle(passing(p)) * 1.8, 2.0));
  return nearer(d, vec2(ln, 3.0));
}

#include station_shade

vec4 glow(vec3 p) {
  float a = 1000.0;
  for (int i = 0; i < 5; i++) a = min(a, length(p - pathLamp(i)));
  float r = length(p - vec3(5.0, 19.3, 22.0));
  float w = length(p - vec3(1.6, 3.2, 18.6));
  vec4 g = vec4(vec3(1.0, 0.64, 0.32) * 0.9, a);
  g = brighter(g, vec4(vec3(1.0, 0.7, 0.4) * 1.6, w));
  g = brighter(g, vec4(vec3(1.0, 0.22, 0.14) * (0.2 + 3.0 * blink(2.8, 0.35, 0.0)), r));
  return brighter(g, vec4(BURN * 3.0, shuttleFire(passing(p)) * 1.8));
}

#define SUN normalize(vec3(-0.75, 0.38, -0.1))

vec3 sky(vec3 rd) {
  vec3 c = clouds(rd, vec3(0.10, 0.15, 0.25), vec3(0.18, 0.11, 0.13)) * 1.1 + stars(rd) * 1.4;
  vec4 b = planet(rd, vec3(-0.45, 0.34, 1.0), 0.34, normalize(vec3(-0.7, 0.55, -0.25)), vec3(0.35, 0.48, 0.62),
                  vec3(0.55, 0.5, 0.44), 1.0);
  return c * (1.0 - b.a) + b.rgb * 0.7;
}

vec3 haze(vec3 rd, vec3 p) { return vec3(0.02, 0.025, 0.035); }

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  vec3 k = plate(p, n, 0.9);
  vec3 al = vec3(0.2, 0.18, 0.165) * (0.4 + 0.9 * fbm3(p * 0.9));
  if (m == 2.0) al = vec3(0.27, 0.26, 0.24) * (0.6 + 0.5 * k.x) * mix(0.5, 1.0, k.y);
  if (m == 3.0) al = vec3(0.26, 0.2, 0.12);
  if (m == 4.0) al = vec3(0.3);
  if (m == 5.0) al = vec3(0.03, 0.045, 0.09) + 0.03 * step(0.9, fract(p.x * 1.6));
  vec3 l = vec3(0.012, 0.016, 0.026) + max(dot(n, SUN), 0.0) * vec3(0.42, 0.42, 0.44);
  for (int i = 0; i < 5; i++) l += lamp(p, n, pathLamp(i) + vec3(0.0, 0.1, 0.0), vec3(1.0, 0.62, 0.32) * 0.7, 1.6);
  l += lamp(p, n, vec3(1.6, 3.2, 17.6), vec3(1.0, 0.65, 0.35), 3.0);
  vec3 c = al * l * mix(0.3, 1.0, openness(p, n));
  if (m == 2.0)
    c += windows(vec2(atan(p.z - 22.0, p.x - 5.0) * 4.2 / 1.1, (p.y + 0.6) / 1.7), 0.6, 1.0) * vec3(1.0, 0.64, 0.32) *
         1.1 * step(abs(n.y), 0.4) * step(p.y, 4.0);
  return c;
}

#include station_march
