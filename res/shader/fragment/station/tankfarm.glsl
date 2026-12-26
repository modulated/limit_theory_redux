#include fragment
#include station_scene

/* A refinery's tank farm under its flare stacks, tankers lifting off over it. */

const float STEP = 0.8;
const float GLOW = 0.04;
const float HAZE = 0.0016;
const float REACH = 420.0;
const float SKY_HAZE = 0.05;
const float EXPOSURE = 1.1;

void stage(out vec3 from, out vec3 to, out float zoom) {
  float z = 24.0 * thereAndBack(150.0);
  from = vec3(-4.0 + 1.5 * sin(clock * 0.05), 10.0, -22.0 + z);
  to = vec3(4.0, 4.5, 40.0 + z);
  zoom = 1.25;
}

vec3 tanker(vec3 p) { return headed(p - vec3(run(120.0, -120.0, 64.0, 0.3), 27.0, 112.0), vec2(-1.0, 0.0)) / 3.0; }
vec3 lighter(vec3 p) {
  float t = fract(clock / 42.0 + 0.1);
  return p - vec3(8.0, 14.0 + 40.0 * t * t, -45.0 + 330.0 * t);
}

vec2 solids(vec3 p) {
  vec2 d = vec2(max(p.y + 4.0 + 0.2 * step(0.5, fract(p.x * 0.1)), abs(p.x) - 60.0), 1.0);
  vec2 c = vec2(everyIn(abs(p.x) - 13.0, 17.0, 0.0, 2.0), everyIn(p.z - 18.0, 20.0, -1.0, 5.0));
  vec3 q = vec3(c.x, p.y - 4.5, c.y);
  float s = length(q) - 6.2;
  d = nearer(d, vec2(s, 2.0));
  float bd = max(abs(length(q) - 6.25) - 0.12,
                 min(abs(q.y) - 0.22, abs(every(atan(q.z, q.x), PI / 3.0) * length(q.xz)) - 0.12));
  float a = every(atan(q.z, q.x) + PI / 6.0, PI / 3.0);
  float lg = max(length(vec2(a * length(q.xz), length(q.xz) - 5.7)) - 0.3, q.y);
  bd = min(bd, lg);
  bd = min(bd, max(abs(length(q.xz) - 1.8) - 0.06, abs(q.y - 6.8) - 0.4));
  d = nearer(d, vec2(bd, 3.0));
  float ax = abs(p.x);
  float pi = length(vec2(ax - 3.4, p.y + 2.2)) - 0.7;
  pi = min(pi, length(vec2(ax - 5.1, p.y + 2.6)) - 0.45);
  pi = min(pi, max(length(vec2(p.y + 2.4, every(p.z - 18.0, 20.0))) - 0.5, 3.4 - ax));
  pi = min(pi, max(box2(vec2(ax - 4.2, every(p.z, 7.0)), vec2(1.7, 0.2)), p.y + 1.4));
  d = nearer(d, vec2(pi, 4.0));
  float st = 1000.0;
  for (int i = 0; i < 3; i++) {
    vec3 b = vec3(-30.0 + 34.0 * float(i), 0.0, 140.0 + 10.0 * float(i));
    float h = 24.0 + 8.0 * hash1(float(i) + 3.0);
    st = min(st, drum((p - b).xz, p.y - h * 0.5, 1.5 - 0.02 * p.y, h * 0.5));
    st = min(st, box(p - b - vec3(6.0, 4.0, 0.0), vec3(5.0, 8.0, 5.0)));
  }
  d = nearer(d, vec2(st, 5.0));
  return nearer(d, vec2(min(shuttle(tanker(p)) * 3.0, shuttle(lighter(p))), 6.0));
}

#include station_shade

vec4 glow(vec3 p) {
  /* The flare, leaning about as it burns */
  vec3 q = p - vec3(4.0, 28.5, 150.0);
  q.x += max(q.y + 4.0, 0.0) * 0.5 * (noise3(vec3(clock * 1.3, q.y * 0.18 - clock * 2.0, 1.0)) - 0.5);
  float f = length(q * vec3(1.2, 0.55, 1.2));
  float a = length(vec3(abs(p.x) - 2.0, p.y + 3.3, every(p.z, 10.0)));
  vec2 c = vec2(everyIn(abs(p.x) - 13.0, 17.0, 0.0, 2.0), everyIn(p.z - 18.0, 20.0, -1.0, 5.0));
  float t = length(vec3(c.x, p.y - 11.9, c.y));
  vec4 g = vec4(vec3(1.0, 0.6, 0.28) * 0.8, a);
  g = brighter(g, vec4(vec3(1.0, 0.2, 0.12) * (0.15 + blink(2.6, 0.4, 0.0)), t));
  g = brighter(g, vec4(vec3(1.0, 0.42, 0.12) * 14.0 * flicker(5.0, 2.0), f));
  g = brighter(g, vec4(TAIL * 7.0, shuttleFire(tanker(p)) * 3.0));
  return brighter(g, vec4(BURN * 2.0, shuttleFire(lighter(p))));
}

#define SUN normalize(vec3(0.75, 0.45, 0.1))

vec3 sky(vec3 rd) {
  vec3 c = clouds(rd, vec3(0.16, 0.13, 0.14), vec3(0.25, 0.12, 0.06)) + stars(rd);
  vec4 b = planet(rd, vec3(-0.42, 0.38, 1.0), 0.36, normalize(vec3(0.85, 0.4, -0.1)), vec3(0.62, 0.44, 0.28),
                  vec3(0.36, 0.24, 0.19), 1.0);
  return c * (1.0 - b.a) + b.rgb * 0.75;
}

vec3 haze(vec3 rd, vec3 p) { return vec3(0.05, 0.035, 0.028); }

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  vec3 k = plate(p, n, 2.2);
  vec3 al = vec3(0.12, 0.11, 0.105) * (0.6 + 0.6 * k.x) * mix(0.5, 1.0, k.y);
  if (m == 2.0) al = vec3(0.26, 0.24, 0.21) * (0.55 + 0.7 * fbm3(p * vec3(0.7, 0.2, 0.7))) * mix(0.6, 1.0, k.y);
  if (m == 3.0) al = vec3(0.16, 0.13, 0.1);
  if (m == 4.0) al = vec3(0.26, 0.15, 0.08);
  vec3 l = vec3(0.012, 0.012, 0.017) + max(dot(n, SUN), 0.0) * vec3(0.6, 0.46, 0.32);
  float z = round(p.z / 10.0) * 10.0;
  l += lamp(p, n, vec3(sign(p.x) * 2.0, -3.2, z), vec3(1.0, 0.6, 0.3) * 1.1, 2.6);
  l += lamp(p, n, vec3(4.0, 28.0, 150.0), vec3(1.0, 0.42, 0.14) * 5.0 * flicker(5.0, 2.0), 18.0);
  vec3 c = al * l * mix(0.3, 1.0, openness(p, n));
  if (m == 5.0) c += windows(p.xy / 1.8, 0.3, 4.0) * vec3(1.0, 0.6, 0.3) * 0.7 * step(0.5, abs(n.z));
  return c;
}

#include station_march
