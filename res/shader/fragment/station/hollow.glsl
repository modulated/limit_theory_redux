#include fragment
#include station_scene

/* A pirate hideout in a hollow rock: shacks and strung lamps round a fire,
   a ship creeping in through the crack and away again. */

const float STEP = 0.6;
const float GLOW = 0.012;
const float HAZE = 0.017;
const float REACH = 170.0;
const float SKY_HAZE = 0.3;
const float EXPOSURE = 1.2;

void stage(out vec3 from, out vec3 to, out float zoom) {
  float z = 5.0 * thereAndBack(110.0);
  from = vec3(-2.0 + 1.5 * sin(clock * 0.05), -1.2, 11.0 + z);
  to = vec3(1.5, 1.4, 40.0 + z);
  zoom = 0.95;
}

/* The ship that comes and goes: in through the crack, about, and out. */
vec3 visitor(vec3 p) {
  float t = fract(clock / 64.0 + 0.2);
  float near = smoothstep(0.0, 0.42, t) * (1.0 - smoothstep(0.58, 1.0, t));
  vec3 q = p - vec3(5.0, 5.0 + 1.5 * near, mix(230.0, 60.0, near));
  q.xz *= turn(3.1416 + 3.1416 * smoothstep(0.43, 0.57, t));
  return q;
}

vec3 bulb(float which) {
  float h = hash1(which + 2.0);
  vec3 c = vec3(1.0, 0.58, 0.24);
  if (h > 0.84)
    c = vec3(0.3, 0.85, 0.7);
  else if (h > 0.63)
    c = vec3(0.95, 0.22, 0.16);
  /* One in a dozen has a bad connection */
  if (fract(h * 37.0) < 0.08) c *= step(0.35, noise3(vec3(clock * 5.0, which, 0.5)));
  return c;
}

float cave(vec3 p) {
  float a = length((p - vec3(0.0, 2.0, 40.0)) / vec3(26.0, 17.0, 48.0)) - 1.0;
  a *= 15.0;
  float b = length(p.xy - vec2(5.0, 5.0 + sin(p.z * 0.05))) - (8.0 + 0.03 * (p.z - 80.0));
  b = p.z > 60.0 ? b : 1000.0;
  float c = min(a, b);
  return -c - 5.0 * (fbm3(p * 0.13) - 0.5) - 0.8 * (fbm3(p * 0.5) - 0.5);
}

float shack(vec3 p, vec3 c, float a, vec3 b) {
  vec3 q = p - c;
  q.xz *= turn(a);
  float d = box(q, b) - 0.08;
  d = min(d, box(q - vec3(b.x * 0.4, b.y + 0.5, 0.0), vec3(b.x * 0.5, 0.5, b.z * 0.6)) - 0.05);
  d = min(d, box(q + vec3(0.0, b.y, b.z + 0.7), vec3(b.x * 1.1, 0.1, 0.8)));
  return d;
}

vec2 solids(vec3 p) {
  vec2 d = vec2(cave(p), 1.0);
  float s = shack(p, vec3(-13.0, -3.0, 24.0), 0.5, vec3(4.0, 2.0, 2.5));
  s = min(s, shack(p, vec3(-16.0, 2.4, 33.0), 0.3, vec3(3.5, 1.8, 3.0)));
  s = min(s, shack(p, vec3(-12.0, 7.0, 42.0), -0.1, vec3(4.0, 1.6, 3.0)));
  s = min(s, shack(p, vec3(14.0, -4.0, 30.0), -0.5, vec3(4.4, 2.2, 3.0)));
  s = min(s, shack(p, vec3(17.0, 1.8, 40.0), -0.35, vec3(3.6, 1.9, 3.0)));
  s = min(s, shack(p, vec3(-9.0, -6.0, 46.0), 0.2, vec3(5.0, 2.0, 4.0)));
  d = nearer(d, vec2(s, 2.0));
  vec3 q = p - vec3(5.0, -5.4, 46.0);
  q.xz *= turn(-0.35);
  q.xy *= turn(0.12);
  float w = max(length(q.xy * vec2(0.8, 1.2)) - 3.4, abs(q.z) - 14.0);
  w = max(w, -(length(q.xy * vec2(0.8, 1.2)) - 3.1));
  w = min(w, max(length(q.xy * vec2(0.8, 1.2)) - 3.5, abs(every(q.z, 3.0)) - 0.2));
  w = max(w, abs(q.z) - 14.0);
  w = max(w, -(length(q - vec3(-2.0, 2.0, -6.0)) - 3.4 - fbm3(q) * 1.5));
  d = nearer(d, vec2(w, 3.0));
  float r = 1000.0;
  r = min(r, rod(p, vec3(-13.0, 1.0, 24.0), vec3(13.0, 0.0, 30.0), 0.05));
  r = min(r, rod(p, vec3(-15.0, 6.0, 34.0), vec3(16.0, 5.0, 40.0), 0.05));
  r = min(r, box(vec3(p.x + 2.0, p.y + 1.9, p.z - 29.0), vec3(12.0, 0.08, 0.5)));
  d = nearer(d, vec2(shuttle(visitor(p)), 3.0));
  return nearer(d, vec2(r, 4.0));
}

#include station_shade

vec4 glow(vec3 p) {
  vec2 a = bulbs(p, vec3(-13.0, 1.3, 24.0), vec3(13.0, 0.3, 30.0), 17.0, 1.8);
  vec2 b = bulbs(p, vec3(-15.0, 6.3, 34.0), vec3(16.0, 5.3, 40.0), 19.0, 1.8);
  vec2 c = bulbs(p, vec3(-9.0, 9.0, 46.0), vec3(12.0, 9.0, 58.0), 13.0, 1.8);
  if (b.x < a.x) a = b + vec2(0.0, 20.0);
  if (c.x < a.x) a = c + vec2(0.0, 40.0);
  vec4 g = vec4(bulb(a.y) * 1.1, a.x);
  g = brighter(g, vec4(vec3(1.0, 0.38, 0.1) * 3.0 * flicker(5.0, 1.0),
                       length((p - vec3(-1.0, -6.2, 33.0)) * vec3(1.0, 0.6, 1.0))));
  vec3 q = visitor(p);
  g = brighter(g, vec4(vec3(0.8, 0.9, 1.0) * 2.0, length(vec3(abs(q.x) - 0.6, q.y, q.z - 2.6))));
  return brighter(g, vec4(TAIL * 2.4, shuttleFire(q)));
}

vec3 sky(vec3 rd) {
  return stars(rd) * 1.5 + clouds(rd, vec3(0.12, 0.18, 0.3), vec3(0.2, 0.1, 0.2)) * 1.6 + vec3(0.03, 0.045, 0.07);
}

vec3 haze(vec3 rd, vec3 p) {
  return vec3(0.045, 0.035, 0.036) +
         vec3(0.05, 0.07, 0.1) * pow(max(dot(rd, normalize(vec3(0.1, 0.02, 1.0))), 0.0), 40.0);
}

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  vec3 k = plate(p, n, m == 2.0 ? 0.9 : 1.4);
  vec3 al = vec3(0.2, 0.165, 0.14) * (0.35 + fbm3(p * 0.9));
  if (m == 2.0)
    al = mix(vec3(0.2, 0.13, 0.09), vec3(0.13, 0.17, 0.17), step(0.5, k.z)) * (0.5 + 0.8 * k.x) * mix(0.4, 1.0, k.y);
  if (m == 3.0) al = vec3(0.17, 0.155, 0.14) * (0.4 + k.x) * mix(0.4, 1.0, k.y);
  if (m == 4.0) al = vec3(0.08, 0.06, 0.05);
  vec3 l = vec3(0.02, 0.018, 0.022);
  l += lamp(p, n, vec3(-1.0, -5.4, 33.0), vec3(1.0, 0.42, 0.14) * 2.6 * flicker(5.0, 1.0), 4.0);
  l += lamp(p, n, vec3(-6.0, -0.4, 25.5), vec3(1.0, 0.55, 0.25) * 0.7, 4.0) +
       lamp(p, n, vec3(7.0, -1.0, 28.0), vec3(1.0, 0.5, 0.25) * 0.7, 4.0) +
       lamp(p, n, vec3(-7.0, 4.4, 35.0), vec3(1.0, 0.5, 0.25) * 0.7, 4.0) +
       lamp(p, n, vec3(8.0, 3.6, 38.0), vec3(0.9, 0.5, 0.35) * 0.7, 4.0) +
       lamp(p, n, vec3(0.0, 7.0, 52.0), vec3(1.0, 0.5, 0.3) * 0.7, 4.0) +
       lamp(p, n, vec3(5.0, 6.0, 90.0), vec3(0.3, 0.45, 0.7) * 1.4, 8.0);
  vec3 c = al * l * mix(0.3, 1.0, openness(p, n));
  if (m == 2.0) {
    vec2 u = vec2(p.x + p.z, p.y) / 1.3;
    vec2 f = fract(u);
    c += step(0.72, hash2(floor(u))) * step(0.25, f.x) * step(f.x, 0.8) * step(0.3, f.y) * step(f.y, 0.75) *
         step(abs(n.y), 0.3) * vec3(1.0, 0.55, 0.22) * 0.9;
  }
  return c;
}

#include station_march
