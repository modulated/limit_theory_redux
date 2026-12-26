#include fragment
#include station_scene

/* A trade hub's container harbour: gantry cranes at work over the stacks,
   freighters crossing beyond. */

const float STEP = 0.8;
const float GLOW = 0.03;
const float HAZE = 0.004;
const float REACH = 420.0;
const float SKY_HAZE = 0.1;
const float EXPOSURE = 1.1;

void stage(out vec3 from, out vec3 to, out float zoom) {
  float z = 26.0 * thereAndBack(160.0);
  from = vec3(-10.0 + 1.5 * sin(clock * 0.05), 13.0, -20.0 + z);
  to = vec3(6.0, 3.0, 60.0 + z);
  zoom = 1.3;
}

vec2 cell(vec3 p) { return floor(vec2(p.x / 4.4, p.z / 13.0)); }

vec3 freighter(vec3 p) {
  return headed(p - vec3(run(110.0, -130.0, 70.0, 0.35), 30.0, 150.0), vec2(-1.0, 0.0)) / 4.0;
}
vec3 lighter(vec3 p) { return p - vec3(20.0, 15.5, run(-40.0, 260.0, 38.0, 0.15)); }

vec2 solids(vec3 p) {
  float dk = max(p.y + 4.0, abs(p.x) - 34.0);
  vec2 d = vec2(dk, 1.0);
  vec2 g = floor(vec2(p.x / 4.4, p.z / 13.0));
  float hh = floor(hash2(g + 2.0) * 4.5);
  if (abs(g.x) > 5.0 || abs(g.x) < 0.6 || g.y < 0.0 || g.y > 12.0) hh = 0.0;
  float top = -4.0 + hh * 2.6;
  vec3 q = vec3(p.x - (g.x + 0.5) * 4.4, every(p.y + 4.0 - 1.3, 2.6), p.z - (g.y + 0.5) * 13.0);
  float c = box(q, vec3(1.9, 1.22, 5.9)) - 0.04;
  c = max(c, p.y - top);
  float cellgap = min(2.2 - abs(q.x), 6.5 - abs(q.z)) + 0.12;
  c = min(max(c, 0.02 * step(hh, 0.5) + (hh < 0.5 ? 100.0 : -100.0)), max(cellgap, 0.15));
  /* (nothing to look for among the stacks from well outside them) */
  float outside = box(p - vec3(2.2, 1.2, 84.5), vec3(24.3, 5.3, 84.6));
  if (outside > 1.0) c = outside;
  d = nearer(d, vec2(c, 2.0));
  /* The cranes, each trolley with a box to carry and a stack to find */
  float which = round((p.z - 24.0) / 52.0);
  float z = every(p.z - 24.0, 52.0);
  float trolley = 11.0 + 7.0 * sin(clock * 0.11 + which * 2.3);
  float hook = 12.6 - 2.3 * (1.0 + sin(clock * 0.17 + which));
  float cr = min(box2(vec2(abs(p.x) - 27.0, z), vec2(0.7)), box(vec3(p.x, p.y - 24.0, z), vec3(29.0, 1.1, 0.9)));
  cr = max(cr, p.y - 25.2);
  cr = min(cr, box(vec3(p.x - trolley, p.y - 22.0, z), vec3(2.0, 1.1, 1.6)));
  cr = min(cr, rod(vec3(p.x - trolley, p.y, z), vec3(0.0, 22.0, 0.0), vec3(0.0, hook + 1.4, 0.0), 0.08));
  cr = min(cr, box(vec3(p.x - trolley, p.y - hook, z), vec3(1.9, 1.2, 5.9)));
  d = nearer(d, vec2(cr, 3.0));
  vec3 s = p - vec3(-46.0, 6.0, 85.0);
  float sh = max(box(s, vec3(8.0, 6.0, 40.0)) - 1.0,
                 -box(vec3(s.xy, every(s.z, 9.0)) - vec3(8.6, 0.0, 0.0), vec3(1.0, 4.6, 3.6)));
  sh = min(sh, box(s - vec3(0.0, 8.5, 34.0), vec3(6.0, 4.0, 7.0)) - 0.5);
  sh = min(sh, min(shuttle(freighter(p)) * 4.0, shuttle(lighter(p))));
  return nearer(d, vec2(sh, 4.0));
}

#include station_shade

vec4 glow(vec3 p) {
  float z = every(p.z - 24.0, 52.0);
  float a = length(vec3(abs(p.x) - 24.0, p.y - 22.4, z));
  float b = length(vec3(abs(p.x) - 33.0, p.y + 3.4, every(p.z, 10.0)));
  vec4 g = vec4(vec3(1.0, 0.82, 0.58) * 2.4, a);
  g = brighter(g, vec4(vec3(1.0, 0.5, 0.22) * 0.5, b));
  g = brighter(g, vec4(TAIL * 9.0, shuttleFire(freighter(p)) * 4.0));
  return brighter(g, vec4(BURN * 2.0, shuttleFire(lighter(p))));
}

vec3 sky(vec3 rd) {
  vec3 c = clouds(rd, vec3(0.08, 0.12, 0.22), vec3(0.2, 0.12, 0.16)) * 1.1 + stars(rd);
  vec4 b = planet(rd, vec3(0.34, 0.12, 1.0), 0.27, normalize(vec3(0.8, 0.45, -0.25)), vec3(0.45, 0.55, 0.68),
                  vec3(0.55, 0.48, 0.42), 1.0);
  return c * (1.0 - b.a) + b.rgb * 0.8;
}

vec3 haze(vec3 rd, vec3 p) { return vec3(0.03, 0.035, 0.05); }

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  vec3 k = plate(p, n, 2.0);
  vec3 al = vec3(0.12, 0.12, 0.13) * (0.6 + 0.6 * k.x);
  if (m == 2.0) {
    vec2 g = cell(p);
    float h = hash2(g * 3.1 + floor((p.y + 4.0) / 2.6) * 7.0);
    al = h < 0.3    ? vec3(0.30, 0.12, 0.06)
         : h < 0.55 ? vec3(0.09, 0.17, 0.2)
         : h < 0.75 ? vec3(0.28, 0.22, 0.1)
                    : vec3(0.2, 0.2, 0.2);
    al *= 0.75 + 0.25 * step(0.4, fract((abs(n.x) > 0.5 ? p.z : p.x) * 1.7));
    al *= 0.6 + 0.7 * fbm3(p * 0.7);
  }
  if (m == 3.0) al = vec3(0.3, 0.2, 0.06);
  if (m == 4.0) al = vec3(0.17, 0.18, 0.2) * (0.6 + 0.6 * k.x);
  vec3 l = vec3(0.015, 0.018, 0.026) + max(dot(n, normalize(vec3(0.8, 0.45, -0.25))), 0.0) * vec3(0.10, 0.095, 0.09);
  float z = round((p.z - 24.0) / 52.0) * 52.0 + 24.0;
  for (int i = -1; i < 2; i++) {
    l += lamp(p, n, vec3(-24.0, 22.4, z + 52.0 * float(i)), vec3(1.0, 0.8, 0.55) * 0.8, 11.0);
    l += lamp(p, n, vec3(24.0, 22.4, z + 52.0 * float(i)), vec3(1.0, 0.8, 0.55) * 0.8, 11.0);
  }
  vec3 c = al * l * mix(0.35, 1.0, openness(p, n));
  if (m == 4.0) c += windows(p.zy / vec2(1.6, 1.4), 0.22, 5.0) * vec3(1.0, 0.65, 0.35) * 0.8 * step(0.5, abs(n.x));
  return c;
}

#include station_march
