#include fragment
#include station_scene

/* The night market of a pirate hideout: a winding lane of stalls the view
   walks down for ever, among others doing the same. */

const float STEP = 0.7;
const float GLOW = 0.02;
const float HAZE = 0.018;
const float REACH = 140.0;
const float SKY_HAZE = 0.3;
const float EXPOSURE = 1.2;

/* How the lane winds. */
float bend(float z) { return 2.4 * sin(z * 0.055); }

/* Someone in the crowd: half of them going the viewer's way, half not. */
vec3 walker(float k) {
  float way = mod(k, 2.0) * 2.0 - 1.0;
  float ahead = mod(k * 4.7 + clock * (way * (0.85 + 0.3 * hash1(k + 4.0)) - 0.6), 52.0) - 2.0;
  float side = (hash1(k + 1.0) < 0.5 ? -1.0 : 1.0) * (0.9 + 1.7 * hash1(k + 7.0));
  return vec3(side + 0.25 * sin(clock * 0.3 + k), -2.6 + 0.05 * abs(sin(clock * 3.2 + k)), clock * 0.6 + ahead);
}

void stage(out vec3 from, out vec3 to, out float zoom) {
  float z = clock * 0.6;
  from = vec3(bend(z) - 0.2, 0.5 + 0.03 * sin(clock * 2.6), z);
  to = vec3(mix(bend(z), bend(z + 20.0), 0.55), 0.7, z + 26.0);
  zoom = 1.0;
}

vec2 solids(vec3 p) {
  p.x -= bend(p.z);
  float ax = abs(p.x);
  float sd = sign(p.x);
  vec2 d = vec2(min(p.y + 2.6, 7.4 - ax - 0.6 * hash1(floor(p.z / 5.0) + sd)), 1.0);
  d = nearer(d, vec2(10.5 - p.y + 1.5 * (noise3(p * 0.3) - 0.5), 1.0));
  float z = p.z - 5.0 * floor(p.z / 5.0) - 2.5, id = floor(p.z / 5.0) + sd * 31.0;
  float w = 3.5 + 0.7 * hash1(id);
  float st = box(vec3(ax - w - 1.7, p.y + 1.9, z), vec3(1.3, 0.65, 2.0)) - 0.05;
  float aw = box(vec3(ax - w - 1.6, p.y - 1.25 + 0.45 * (w + 1.6 - ax), z), vec3(1.75, 0.04, 2.25));
  st = min(st, rod(vec3(ax - w - 0.2, p.y, abs(z) - 2.0), vec3(0.0, -2.6, 0.0), vec3(0.0, 0.9, 0.0), 0.05));
  d = nearer(d, vec2(st, 2.0));
  d = nearer(d, vec2(aw * 0.9, 3.0));
  vec3 g = vec3(ax - w - 0.9, p.y + 1.15, z);
  vec2 gi = vec2(everyIn(g.x, 0.55, -1.0, 1.0), everyIn(g.z, 0.6, -3.0, 3.0));
  float go = length(vec3(gi.x, g.y, gi.y)) - 0.12 - 0.1 * hash2(floor(g.xz / vec2(0.55, 0.6) + 0.5) + id);
  d = nearer(d, vec2(go, 4.0));
  float up = box(vec3(ax - 6.6, every(p.y - 4.6, 3.2), z), vec3(1.2, 1.1, 2.2)) - 0.05;
  up = max(up, 2.6 - p.y);
  d = nearer(d, vec2(up, 5.0));
  float pi = length(vec2(ax - 5.1, p.y - 7.6)) - 0.25;
  pi = min(pi, length(vec2(p.x - 1.3, p.y - 8.8)) - 0.4);
  pi = min(pi, max(length(vec2(every(p.z, 10.0) - 3.0, p.y - 7.0)) - 0.12, ax - 7.0));
  d = nearer(d, vec2(pi, 6.0));
  float si = box(vec3(ax - 4.7, p.y - 3.2, z - 1.2), vec3(0.75, 0.55, 0.06));
  d = nearer(d, vec2(si, 7.0));
  float fg = 1000.0;
  for (int i = 0; i < 11; i++) {
    vec3 q = p - walker(float(i));
    fg = min(fg, rod(q, vec3(0.0, 0.3, 0.0), vec3(0.0, 1.2, 0.0), 0.24));
    fg = min(fg, length(q - vec3(0.0, 1.68, 0.0)) - 0.17);
  }
  return nearer(d, vec2(fg, 8.0));
}

#include station_shade

vec4 glow(vec3 p) {
  p.x -= bend(p.z);
  float ax = abs(p.x), sd = sign(p.x), z = p.z - 5.0 * floor(p.z / 5.0) - 2.5, id = floor(p.z / 5.0) + sd * 31.0;
  float w = 3.5 + 0.7 * hash1(id);
  float a = length(vec3(ax - w - 1.2, p.y - 0.55, z));
  float s =
      length(vec3(everyIn(p.x, 1.5, -3.0, 3.0), p.y - 4.4 + 0.05 * (16.0 - p.x * p.x) * 0.5, every(p.z - 3.0, 8.0)));
  float h = hash1(round(p.x / 1.5) + round((p.z - 3.0) / 8.0) * 3.0);
  return a < s ? vec4(vec3(1.0, 0.55, 0.22) * 0.9, a)
               : vec4((h < 0.5    ? vec3(1.0, 0.5, 0.2)
                       : h < 0.75 ? vec3(0.95, 0.2, 0.15)
                                  : vec3(0.3, 0.8, 0.7)) *
                          0.7,
                      s);
}

vec3 sky(vec3 rd) { return vec3(0.04); }

vec3 haze(vec3 rd, vec3 p) { return vec3(0.075, 0.042, 0.034); }

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  p.x -= bend(p.z);
  float sd = sign(p.x), id = floor(p.z / 5.0) + sd * 31.0;
  vec3 k = plate(p, n, 1.0);
  vec3 al = vec3(0.14, 0.12, 0.11) * (0.5 + 0.6 * k.x) * mix(0.4, 1.0, k.y);
  if (m == 2.0) al = vec3(0.17, 0.11, 0.07);
  if (m == 3.0) al = mix(vec3(0.3, 0.1, 0.06), vec3(0.26, 0.2, 0.12), step(0.5, fract(p.z * 1.1)));
  if (m == 3.0 && hash1(id + 0.3) > 0.5)
    al = mix(vec3(0.07, 0.17, 0.17), vec3(0.22, 0.2, 0.15), step(0.5, fract(p.z * 1.1)));
  if (m == 4.0) {
    float h = hash2(floor(p.xz * 2.0));
    al = h < 0.4 ? vec3(0.32, 0.15, 0.05) : h < 0.7 ? vec3(0.22, 0.24, 0.08) : vec3(0.3, 0.07, 0.05);
  }
  if (m == 5.0) al = vec3(0.13, 0.12, 0.12) * (0.5 + k.x);
  if (m == 6.0) al = vec3(0.13, 0.09, 0.07);
  if (m == 8.0) al = vec3(0.03, 0.028, 0.03);
  float w = 3.5 + 0.7 * hash1(id);
  vec3 l = vec3(0.02, 0.018, 0.022);
  for (int i = -1; i < 2; i++) {
    float ii = floor(p.z / 5.0) + float(i);
    float w1 = 3.5 + 0.7 * hash1(ii + 31.0), w2 = 3.5 + 0.7 * hash1(ii - 31.0);
    l += lamp(p, n, vec3(w1 + 1.2, 0.5, ii * 5.0 + 2.5), vec3(1.0, 0.55, 0.24) * 0.9, 1.7) +
         lamp(p, n, vec3(-w2 - 1.2, 0.5, ii * 5.0 + 2.5), vec3(1.0, 0.55, 0.24) * 0.9, 1.7);
  }
  vec3 c = al * l * mix(0.35, 1.0, openness(p + vec3(bend(p.z), 0.0, 0.0), n));
  if (m == 1.0 && n.y > 0.7) c += vec3(0.10, 0.05, 0.025) * pow(fbm3(p * vec3(0.8, 1.0, 0.5)), 2.0) * 1.6;
  if (m == 5.0) c += windows(vec2(p.z, p.y - 0.4) / 1.05, 0.35, id) * vec3(1.0, 0.55, 0.24) * 0.7;
  if (m == 7.0) {
    float z = p.z - 5.0 * floor(p.z / 5.0) - 2.5;
    vec2 u = vec2(abs(p.x) - 4.7, p.y - 3.2);
    float q = hash1(id + 0.7);
    float g = q < 0.33   ? abs(length(u) - 0.3) - 0.05
              : q < 0.66 ? min(abs(abs(u.x) + abs(u.y) * 0.9 - 0.36) - 0.045, length(u) - 0.09)
                         : min(box2(u, vec2(0.42, 0.05)), min(box2(u - vec2(0.0, 0.24), vec2(0.28, 0.05)),
                                                              box2(u + vec2(0, 0.24), vec2(0.28, 0.05))));
    vec3 cc = hash1(id + 0.1) < 0.5 ? vec3(1.0, 0.28, 0.16) : vec3(0.25, 0.85, 0.75);
    /* Some of the signs are failing */
    if (hash1(id + 0.9) > 0.72) cc *= 0.15 + 0.85 * step(0.4, noise3(vec3(clock * 6.0, id, 0.5)));
    c = cc * 0.05 + cc * 1.5 * smoothstep(0.02, -0.01, g);
  }
  return c;
}

#include station_march
