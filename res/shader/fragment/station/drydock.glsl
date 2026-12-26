#include fragment
#include station_scene

/* Under a hull in a shipyard's dry dock, held on its props: a welder on its
   flank, sleds passing beneath. */

const float STEP = 0.75;
const float GLOW = 0.03;
const float HAZE = 0.012;
const float REACH = 200.0;
const float SKY_HAZE = 0.4;
const float EXPOSURE = 1.15;

void stage(out vec3 from, out vec3 to, out float zoom) {
  float z = 14.0 * thereAndBack(120.0);
  from = vec3(-12.0, -5.6 + 0.15 * sin(clock * 0.12), -13.0 + z);
  to = vec3(-0.5, 1.6, 22.0 + z);
  zoom = 1.0;
}

/* The lamps of the inspectors' sleds under the keel. */
vec3 sled(float i) {
  return vec3(-5.4 + 1.2 * sin(clock * 0.3 + i * 2.6), -5.2 + 0.8 * sin(clock * 0.4 + i),
              run(95.0, -6.0, 41.0, i * 0.41));
}

float hull(vec3 p) {
  float z = clamp((p.z - 2.0) / 90.0, 0.0, 1.0);
  float r = mix(4.0, 9.0, smoothstep(0.0, 0.3, z));
  vec2 q = vec2(p.x, (p.y - 6.0) * 1.35);
  float d = max(mix(length(q) - r, box2(q, vec2(r * 0.72)) - 1.2, 0.55), max(2.0 - p.z, p.z - 120.0));
  d = min(d, box(p - vec3(0.0, -1.2, 60.0), vec3(1.2, 2.2, 44.0)) - 0.3);
  return d;
}

vec2 solids(vec3 p) {
  vec2 d = vec2(min(p.y + 9.0, min(24.0 - abs(p.x), 26.0 - p.y)), 1.0);
  float h = hull(p);
  h += 0.05 * step(0.5, fract(p.z * 0.22)) * step(0.3, fract(p.y * 0.4));
  d = nearer(d, vec2(h, 2.0));
  float z = every(p.z - 14.0, 20.0), ax = abs(p.x);
  float a = rod(vec3(ax, p.y, z), vec3(16.0, -9.0, 0.0), vec3(9.6, 1.6, 0.0), 0.55);
  a = min(a, rod(vec3(ax, p.y, z), vec3(16.0, -3.0, 0.0), vec3(11.8, -1.6, 0.0), 0.3));
  a = min(a, box(vec3(ax - 16.0, p.y + 7.5, z), vec3(2.0, 1.6, 2.2)));
  a = min(a, box(vec3(ax - 9.4, p.y - 2.0, z), vec3(0.8, 1.6, 1.8)));
  a = max(a, -p.z);
  d = nearer(d, vec2(a, 3.0));
  float kb = box(vec3(p.x, p.y + 6.7, every(p.z, 10.0)), vec3(1.7, 2.0, 0.9));
  kb = max(kb, -p.z);
  d = nearer(d, vec2(kb, 4.0));
  float tb = max(box2(vec2(ax - 20.5, every(p.y + 2.0, 7.0)), vec2(3.0, 0.2)), p.y - 20.0);
  tb = min(tb, length(vec2(ax - 17.7, every(p.y + 2.0, 7.0) - 1.1)) - 0.07);
  d = nearer(d, vec2(tb, 4.0));
  float ho = rod(p, vec3(-6.0, -8.8, 6.0), vec3(-3.0, -8.8, 18.0), 0.18);
  ho = min(ho, rod(p, vec3(-3.0, -8.8, 18.0), vec3(-2.4, 1.0, 22.0), 0.18));
  return nearer(d, vec2(ho, 5.0));
}

#include station_shade

vec4 glow(vec3 p) {
  float a = length(vec3(abs(p.x) - 14.0, p.y + 8.2, every(p.z - 4.0, 20.0)));
  float b = length(vec3(abs(p.x) - 23.4, every(p.y - 1.6, 7.0), every(p.z, 8.0)));
  vec4 g = vec4(vec3(0.9, 0.92, 1.0), a);
  g = brighter(g, vec4(vec3(1.0, 0.6, 0.3) * 0.6, b));
  g = brighter(g, vec4(ARC * 5.0 * arc(1.0), length(p - vec3(-4.9, 1.4, 24.0))));
  g = brighter(g, vec4(vec3(1.0, 0.75, 0.45) * 1.3, length(p - sled(0.0))));
  return brighter(g, vec4(vec3(1.0, 0.75, 0.45) * 1.3, length(p - sled(1.0))));
}

vec3 sky(vec3 rd) { return vec3(0.03); }

vec3 haze(vec3 rd, vec3 p) {
  return mix(vec3(0.06, 0.068, 0.082), vec3(0.05, 0.05, 0.06), smoothstep(-0.1, 0.4, rd.y));
}

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  vec3 k = plate(p, n, m == 2.0 ? 2.2 : 1.8);
  vec3 al = vec3(0.12, 0.12, 0.13) * (0.6 + 0.6 * k.x) * mix(0.5, 1.0, k.y);
  if (m == 2.0)
    al = mix(vec3(0.24, 0.25, 0.27), vec3(0.30, 0.13, 0.07), step(0.86, k.z)) * (0.55 + 0.5 * k.x) *
         mix(0.3, 1.0, k.y);
  if (m == 3.0) al = vec3(0.32, 0.22, 0.06) * (0.6 + 0.6 * fbm3(p));
  if (m == 5.0) al = vec3(0.05);
  vec3 l = vec3(0.02, 0.022, 0.028);
  float z = round((p.z - 4.0) / 20.0) * 20.0 + 4.0;
  for (int i = -1; i < 2; i++) {
    l += lamp(p, n, vec3(-14.0, -8.2, z + 20.0 * float(i)), vec3(0.95, 0.95, 1.0) * 0.8, 5.0);
    l += lamp(p, n, vec3(14.0, -8.2, z + 20.0 * float(i)), vec3(0.95, 0.95, 1.0) * 0.8, 5.0);
  }
  l += lamp(p, n, vec3(-5.6, 1.1, 23.4), ARC * 3.6 * arc(1.0), 2.5);
  l += lamp(p, n, vec3(sign(p.x) * 23.0, p.y, round(p.z / 8.0) * 8.0), vec3(1.0, 0.6, 0.3) * 0.3, 2.5);
  float w = m == 1.0 && n.y > 0.7 ? 0.5 : 0.0;
  vec3 c = al * l * mix(0.3, 1.0, openness(p, n));
  if (w > 0.0)
    c += vec3(0.35, 0.22, 0.03) * step(0.5, fract((p.x + p.z) * 0.5)) * smoothstep(0.5, 0.4, abs(abs(p.x) - 6.0)) *
         0.25;
  return c;
}

#include station_march
