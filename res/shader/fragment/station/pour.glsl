#include fragment
#include station_scene

/* A refinery's casting floor: metal running down the channel between the
   furnaces, the crucible tipping, filling and tipping again. */

const float STEP = 0.8;
const float GLOW = 0.05;
const float HAZE = 0.016;
const float REACH = 200.0;
const float SKY_HAZE = 1.0;
const float EXPOSURE = 1.1;

void stage(out vec3 from, out vec3 to, out float zoom) {
  float z = 9.0 * thereAndBack(120.0);
  from = vec3(-5.6, 4.6, -2.0 + z);
  to = vec3(1.0, -1.0 + 0.5 * sin(clock * 0.06), 34.0 + z);
  zoom = 1.2;
}

/* How far the crucible is tipped: 0 upright, 1 pouring. */
float pouring() {
  float t = fract(clock / 26.0 + 0.2);
  return smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.62, 0.74, t));
}

/* A spark thrown up where the metal lands. */
vec3 spark(float i) {
  float t = fract(clock * 0.9 + i * 0.27);
  float a = i * 2.4 + floor(clock * 0.9 + i * 0.27) * 1.7;
  return vec3(0.4 + 2.6 * t * cos(a), -6.0 + 5.2 * t * (1.0 - t) * (1.0 + 0.4 * sin(a * 3.0)),
              33.0 + 2.6 * t * sin(a));
}

vec2 solids(vec3 p) {
  vec2 d = vec2(min(20.0 - abs(p.x), 22.0 - p.y), 1.0);
  float fl = p.y + 6.0;
  fl = max(fl, -(box2(vec2(p.x, p.y + 6.0), vec2(2.2, 1.1))));
  d = nearer(d, vec2(fl, 1.0));
  d = nearer(d, vec2(p.y + 6.5 + 0.04 * noise3(vec3(p.xz * vec2(2.0, 0.7), 1.0)), 9.0));
  float ax = abs(p.x), z = every(p.z - 6.0, 18.0);
  float f = drum(vec2(ax - 11.5, z), p.y, 4.4, 7.0);
  f = min(f, drum(vec2(ax - 11.5, z), p.y - 8.0, 2.6 - 0.05 * p.y, 2.0));
  float hoop = max(abs(length(vec2(ax - 11.5, z)) - 4.5) - 0.18, abs(everyIn(p.y, 2.6, -2.0, 2.0)) - 0.2);
  float mouth = box(vec3(ax - 7.0, p.y + 3.6, z), vec3(1.2, 1.1, 1.3));
  f = max(f, -mouth);
  d = nearer(d, vec2(min(f, hoop), 2.0));
  float sp = max(box2(vec2(p.y + 5.4 + (ax - 2.0) * -0.25, z), vec2(0.25, 0.9)), max(ax - 7.4, 2.0 - ax));
  d = nearer(d, vec2(sp, 3.0));
  float pi = length(vec2(ax - 6.5, p.y - 10.0)) - 0.7;
  pi = min(pi, length(vec2(ax - 8.2, p.y - 11.4)) - 0.45);
  pi = min(pi, length(vec2(ax - 17.0, every(p.y, 3.0))) - 0.4);
  pi = min(pi, max(length(vec2(every(p.x, 3.4), every(p.z, 18.0) - 7.0)) - 0.35, 8.0 - p.y));
  d = nearer(d, vec2(pi, 3.0));
  float tr = box(vec3(p.x, p.y - 14.0, every(p.z, 18.0) - 9.0), vec3(20.0, 0.5, 0.5));
  tr = min(tr, box(vec3(ax - 4.4, p.y - 13.2, 0.0), vec3(0.3, 0.4, 10000.0)));
  d = nearer(d, vec2(tr, 4.0));
  vec3 q = p - vec3(0.0, 3.6, 33.0);
  vec3 hung = q;
  q.xy *= turn(-0.42 * pouring());
  float cr = max(length(q * vec3(1.0, 0.8, 1.0)) - 3.1, q.y - 1.6);
  cr = max(cr, -(length((q - vec3(0.0, 0.6, 0.0)) * vec3(1.0, 0.8, 1.0)) - 2.7));
  cr = min(cr, rod(vec3(abs(hung.x), hung.yz), vec3(3.2, 0.0, 0.0), vec3(1.2, 9.6, 0.0), 0.14));
  d = nearer(d, vec2(cr, 4.0));
  float cat = box2(vec2(p.x + 7.3, p.y - 1.6), vec2(1.0, 0.1));
  cat = min(cat, length(vec2(p.x + 6.4, p.y - 2.7)) - 0.06);
  cat = min(cat, max(length(vec2(p.x + 6.4, every(p.z, 2.0))) - 0.05, abs(p.y - 2.2) - 0.5));
  cat = max(cat, p.z - 30.0);
  return nearer(d, vec2(cat, 4.0));
}

#include station_shade

vec4 glow(vec3 p) {
  float ax = abs(p.x);
  float a = length(vec2(max(ax - 1.9, 0.0), p.y + 6.4));
  float z = every(p.z - 6.0, 18.0);
  float m = length(vec3(ax - 7.6, p.y + 3.9, z));
  float wide = pouring();
  vec4 g = vec4(vec3(1.0, 0.33, 0.06) * 0.42, a);
  float furnace = round((p.z - 6.0) / 18.0) + sign(p.x) * 5.0;
  g = brighter(g, vec4(vec3(1.0, 0.42, 0.1) * 1.5 * flicker(3.0, furnace), m));
  if (wide < 0.02) return g;
  float s = max(rod(p, vec3(1.9, 3.4, 33.0), vec3(0.4, -6.0, 33.0), 0.05), 0.0);
  g = brighter(g, vec4(vec3(1.0, 0.55, 0.2) * 2.6 * wide * flicker(9.0, 1.0), s));
  for (int i = 0; i < 4; i++) g = brighter(g, vec4(vec3(1.0, 0.62, 0.25) * 0.8 * wide, length(p - spark(float(i)))));
  return g;
}

vec3 sky(vec3 rd) { return vec3(0.02); }

vec3 haze(vec3 rd, vec3 p) {
  return mix(vec3(0.17, 0.07, 0.028), vec3(0.035, 0.032, 0.036), smoothstep(-0.35, 0.45, rd.y));
}

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  if (m == 9.0) {
    float q = fbm3(vec3(p.x * 1.3, p.z * 0.5 + clock * 0.4, 3.0));
    return mix(vec3(0.16, 0.03, 0.01), vec3(2.6, 0.95, 0.22), smoothstep(0.36, 0.56, q));
  }
  vec3 k = plate(p, n, m == 2.0 ? 1.3 : 2.0);
  vec3 al = vec3(0.13, 0.12, 0.115) * (0.6 + 0.6 * k.x) * mix(0.5, 1.0, k.y) * (0.6 + 0.7 * fbm3(p * 0.8));
  if (m == 3.0) al *= vec3(1.5, 1.1, 0.8);
  if (m == 4.0) al = vec3(0.12, 0.11, 0.10);
  vec3 l = vec3(0.02, 0.022, 0.028);
  l += lamp(p, n, vec3(0.0, -5.8, p.z), vec3(1.0, 0.36, 0.09) * 1.5, 2.6);
  l += lamp(p, n, vec3(1.0, -2.0, 32.0), vec3(1.0, 0.5, 0.18) * (0.5 + 2.7 * pouring() * flicker(9.0, 1.0)), 3.4);
  float z = round((p.z - 6.0) / 18.0) * 18.0 + 6.0;
  l += lamp(p, n, vec3(sign(p.x) * 6.4, -3.4, z), vec3(1.0, 0.42, 0.12) * 1.6, 2.4);
  l += max(n.y, 0.0) * vec3(0.05, 0.07, 0.1);
  return al * l * mix(0.3, 1.0, openness(p, n));
}

#include station_march
