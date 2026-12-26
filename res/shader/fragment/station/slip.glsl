#include fragment
#include station_scene

/* A shipyard's building slip: a hull half plated between the gantries,
   welders at work on it, a crane bringing the next plate. */

const float STEP = 0.8;
const float GLOW = 0.03;
const float HAZE = 0.013;
const float REACH = 220.0;
const float SKY_HAZE = 0.4;
const float EXPOSURE = 1.15;

void stage(out vec3 from, out vec3 to, out float zoom) {
  float z = 13.0 * thereAndBack(130.0);
  from = vec3(-8.6, 6.4 + 0.2 * sin(clock * 0.11), -3.0 + z);
  to = vec3(1.0, 1.0, 34.0 + z);
  zoom = 1.15;
}

vec3 weld(float i) {
  if (i < 0.5) return vec3(-4.6, 4.6, 29.0);
  if (i < 1.5) return vec3(-6.4, 0.6, 44.0);
  return vec3(-2.0, 5.8, 53.0);
}

/* The lamps of the fitters' sleds, up and down the hull. */
vec3 sled(float i) { return vec3(-8.3, 1.0 + 3.0 * sin(clock * 0.21 + i * 2.0), run(6.0, 78.0, 34.0, i * 0.37)); }

float hull(vec3 p) {
  float z = clamp((p.z - 8.0) / 70.0, 0.0, 1.0);
  float r = mix(3.2, 7.0, smoothstep(0.0, 0.35, z)) * mix(1.0, 0.75, smoothstep(0.75, 1.0, z));
  return max(length(vec2(p.x * 0.95, (p.y - 1.0) * 1.25)) - r, max(8.0 - p.z, p.z - 78.0));
}

vec2 solids(vec3 p) {
  vec2 d = vec2(min(p.y + 9.0, min(26.0 - abs(p.x), 24.0 - p.y)), 1.0);
  float h = hull(p);
  float sh = abs(h + 0.12) - 0.1;
  float cut = p.z - (34.0 + 5.0 * sin(p.y * 0.9) + 4.0 * hash2(floor(p.xy * 0.7)));
  cut = max(cut, -(p.y + 1.5 + 3.0 * sin(p.z * 0.25)));
  float skin = max(sh, cut < 0.0 ? -cut : -1.0);
  float ribs = max(abs(h + 0.45) - 0.35, abs(every(p.z, 3.2)) - 0.22);
  float keel = box(p - vec3(0.0, -4.6, 43.0), vec3(0.7, 0.5, 35.0));
  float str = max(abs(h + 0.4) - 0.18, abs(every(p.y, 3.0)) - 0.13);
  d = nearer(d, vec2(skin, 2.0));
  d = nearer(d, vec2(min(min(ribs, keel), str), 3.0));
  d = nearer(d, vec2(max(h + 3.2, box2(vec2(every(p.z, 9.0), every(p.y, 2.2)), vec2(3.6, 0.8))), 5.0));
  float ax = abs(p.x), z = every(p.z, 16.0);
  float g = box2(vec2(ax - 12.0, z), vec2(0.45));
  g = max(g, p.y - 17.0);
  g = min(g, box(vec3(ax, p.y - 17.0, z), vec3(12.5, 0.7, 0.6)));
  float cat = box2(vec2(ax - 10.6, everyIn(p.y + 1.0, 5.0, -1.0, 2.0)), vec2(1.3, 0.12));
  float ra = box2(vec2(ax - 9.4, everyIn(p.y, 5.0, -1.0, 2.0) - 0.1), vec2(0.05, 0.05));
  vec3 q = vec3(ax - 11.3, every(p.y, 2.5), every(p.z, 4.0));
  float br = min(length(q.xz) - 0.09, length(vec2(q.x, (q.z + q.y * 1.6) * 0.53)) - 0.06);
  br = max(br, p.y - 16.0);
  d = nearer(d, vec2(min(min(g, cat), min(ra, br)), 4.0));
  vec3 hook = vec3(-4.0, 9.0 + 1.6 * sin(clock * 0.13), 27.0 + 11.0 * sin(clock * 0.06));
  float cr = rod(p, vec3(hook.x, 17.0, hook.z), hook, 0.06);
  cr = min(cr, box(p - hook + vec3(0.0, 0.8, 0.0), vec3(2.2, 0.25, 1.9)));
  return nearer(d, vec2(cr, 4.0));
}

#include station_shade

vec4 glow(vec3 p) {
  float a = length(vec3(abs(p.x) - 11.0, p.y - 15.6, every(p.z, 16.0)));
  vec4 g = vec4(vec3(1.0, 0.8, 0.55) * 1.6, a);
  for (int i = 0; i < 3; i++) {
    float k = float(i);
    g = brighter(g, vec4(ARC * 6.0 * arc(k), length(p - weld(k))));
    g = brighter(g, vec4(vec3(1.0, 0.62, 0.3) * 0.7, length(p - sled(k))));
  }
  return g;
}

vec3 sky(vec3 rd) { return vec3(0.02, 0.03, 0.05) + stars(rd); }

vec3 haze(vec3 rd, vec3 p) {
  return mix(vec3(0.05, 0.055, 0.065), vec3(0.16, 0.13, 0.10), smoothstep(-0.2, 0.6, rd.y)) * 0.8;
}

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  vec3 k = plate(p, n, m == 2.0 ? 1.6 : 2.4);
  vec3 al = vec3(0.13, 0.135, 0.15) * (0.6 + 0.6 * k.x) * mix(0.5, 1.0, k.y);
  if (m == 2.0)
    al = mix(vec3(0.30, 0.29, 0.27), vec3(0.36, 0.2, 0.12), step(0.8, k.z)) * (0.5 + 0.6 * k.x) * mix(0.35, 1.0, k.y);
  if (m == 3.0) al = vec3(0.33, 0.17, 0.09);
  if (m == 4.0) al = vec3(0.3, 0.22, 0.07) * 0.8;
  if (m == 5.0) al = vec3(0.1);
  float z = round(p.z / 16.0) * 16.0;
  vec3 l = vec3(0.035, 0.04, 0.05);
  for (int i = -1; i < 2; i++) {
    l += lamp(p, n, vec3(-11.0, 15.6, z + 16.0 * float(i)), vec3(1.0, 0.8, 0.55) * 0.55, 6.0);
    l += lamp(p, n, vec3(11.0, 15.6, z + 16.0 * float(i)), vec3(1.0, 0.8, 0.55) * 0.5, 6.0);
  }
  l += lamp(p, n, vec3(-5.4, 5.2, 28.5), ARC * 3.0 * arc(0.0), 2.4) +
       lamp(p, n, vec3(-7.6, 0.6, 43.5), ARC * 3.0 * arc(1.0), 2.4) +
       lamp(p, n, vec3(-2.4, 7.0, 52.0), ARC * 2.4 * arc(2.0), 2.4);
  vec3 c = al * l * mix(0.3, 1.0, openness(p, n));
  if (m == 1.0 && n.x * sign(p.x) < -0.5)
    c += vec3(1.0, 0.7, 0.4) * 0.35 * step(0.86, k.z) * step(0.3, fract(p.y / 2.4)) * step(fract(p.y / 2.4), 0.5);
  return c;
}

#include station_march
