#include fragment
#include station_scene

/* The great hall of a trade hub: the view goes on down it for ever, ships
   passing both ways below the galleries, the planet at its open end. */

const float STEP = 0.85;
const float GLOW = 0.02;
const float HAZE = 0.011;
const float REACH = 260.0;
const float SKY_HAZE = 0.35;
const float EXPOSURE = 1.1;

void stage(out vec3 from, out vec3 to, out float zoom) {
  float z = clock * 1.2;
  from = vec3(-3.0, 3.0 + 0.4 * sin(clock * 0.07), z);
  to = vec3(1.0 + 1.5 * sin(clock * 0.05), 3.6, z + 60.0);
  zoom = 1.35;
}

/* The ships in the lanes: one overtaking the view, one coming up the hall. */
vec3 outbound(vec3 p) { return p - vec3(2.2, -0.7, clock * 1.2 + run(-25.0, 235.0, 46.0, 0.25)); }
vec3 inbound(vec3 p) { return p - vec3(8.4, -0.4, clock * 1.2 + run(235.0, -30.0, 38.0, 0.6)); }
vec3 courier(vec3 p) { return p - vec3(6.0, 5.6, clock * 1.2 + run(-20.0, 235.0, 27.0, 0.1)); }

vec2 solids(vec3 p) {
  float r = length(vec2(p.x, max(p.y - 7.0, 0.0)));
  float ax = abs(p.x);
  float wall = 16.0 - r;
  wall = min(wall, p.y + 11.0);
  float fy = every(p.y + 1.0, 4.0);
  float bal = max(box2(vec2(ax - 15.6, fy), vec2(1.7 + 0.5 * sin(p.z * 0.1), 0.28)), p.y - 9.0);
  float z = every(p.z, 14.0);
  float rib = max(abs(r - 15.3) - 0.9, abs(z) - 0.55);
  rib = min(rib, max(abs(r - 14.4) - 0.18, abs(z) - 0.9));
  float col = length(vec2(ax - 13.9, z)) - 0.32;
  col = max(col, p.y - 7.0);
  float br = box(vec3(p.x, p.y + 3.0 - 0.02 * p.x * p.x * -0.3, every(p.z - 31.0, 56.0)), vec3(15.0, 0.3, 1.3));
  float cn = box(vec3(p.x, p.y - 9.0, 0.0), vec3(1.1, 0.25, 100000.0));
  vec2 d = vec2(wall, 1.0);
  d = nearer(d, vec2(bal, 2.0));
  d = nearer(d, vec2(min(rib, col), 3.0));
  d = nearer(d, vec2(min(br, cn), 2.0));
  vec3 q = outbound(p);
  float s = box(q, vec3(1.5, 0.9, 6.0)) - 0.3;
  s = min(s, box(q - vec3(0.0, 1.2, -3.0), vec3(0.9, 0.6, 2.0)) - 0.1);
  s = min(s, box(vec3(abs(q.x) - 2.3, q.y + 0.2, q.z + 3.0), vec3(0.7, 0.6, 2.6)) - 0.1);
  q = inbound(p);
  s = min(s, box(q, vec3(2.2, 1.4, 9.0)) - 0.4);
  s = min(s, shuttle(courier(p)));
  return nearer(d, vec2(s, 4.0));
}

#include station_shade

vec4 glow(vec3 p) {
  float ax = abs(p.x);
  float a = length(vec3(ax - 13.2, every(p.y + 0.2, 4.0), every(p.z, 14.0)));
  if (p.y > 7.0) a = 9.0;
  /* The traffic too far to see as ships: red going away, white coming */
  float way = p.x > 0.0 ? 1.0 : -1.0;
  float z = p.z - way * clock * 7.0;
  float lane = length(vec3(everyIn(p.x - 1.0, 2.6, -1.0, 1.0), p.y + 0.4 + 0.35 * sin(floor(z / 9.0) * 3.0),
                           every(z + hash1(round((p.x - 1.0) / 2.6)) * 9.0, 9.0) * 0.35));
  if (p.z - clock * 1.2 < 16.0) lane = 5.0;
  vec4 g = vec4(vec3(1.0, 0.66, 0.34) * 0.9, a);
  g = brighter(g, vec4((p.x > 0.0 ? TAIL : vec3(0.7, 0.86, 1.0)) * 0.58, lane));
  vec3 q = outbound(p);
  g = brighter(g, vec4(TAIL * 2.0, length(vec3(abs(q.x) - 2.3, q.y + 0.2, q.z + 6.0))));
  q = inbound(p);
  g = brighter(g, vec4(vec3(0.8, 0.9, 1.0) * 1.6, length(vec3(abs(q.x) - 1.6, q.y, q.z + 9.6))));
  return brighter(g, vec4(BURN * 1.5, shuttleFire(courier(p))));
}

vec3 sky(vec3 rd) {
  vec3 sun = normalize(vec3(0.7, 0.35, -0.2));
  vec3 c = clouds(rd, vec3(0.10, 0.16, 0.3), vec3(0.25, 0.12, 0.2)) + stars(rd);
  vec4 b = planet(rd, vec3(0.12, -0.02, 1.0), 0.13, sun, vec3(0.35, 0.6, 0.95), vec3(0.75, 0.68, 0.6), 0.0);
  return mix(c, b.rgb * 1.6, b.a) + b.rgb * (1.0 - b.a);
}

vec3 haze(vec3 rd, vec3 p) {
  return mix(vec3(0.05, 0.06, 0.085), vec3(0.12, 0.135, 0.17), pow(max(rd.z, 0.0), 30.0));
}

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  vec3 k = plate(p, n, m == 1.0 ? 2.0 : 0.9);
  vec3 al = vec3(0.16, 0.17, 0.19) * (0.6 + 0.7 * k.x) * mix(0.5, 1.0, k.y);
  if (m == 3.0) al = vec3(0.2, 0.17, 0.13);
  if (m == 4.0) al = vec3(0.24, 0.22, 0.2) * (0.5 + k.x);
  float z = round(p.z / 14.0) * 14.0, y = round((p.y + 0.2) / 4.0) * 4.0 - 0.2;
  vec3 l = vec3(0.0);
  for (int i = -1; i < 2; i++)
    l += lamp(p, n, vec3(sign(p.x) * 13.2, min(y, 6.0), z + float(i) * 14.0), vec3(1.0, 0.62, 0.32) * 0.8, 2.2);
  l += lamp(p, n, vec3(0.0, 2.0, p.z + 4.0), vec3(0.5, 0.65, 0.9) * 0.35, 6.0);
  l += vec3(0.05, 0.06, 0.08) + max(n.z * -1.0, 0.0) * 0.02;
  vec3 c = al * l * mix(0.35, 1.0, openness(p, n));
  if (m == 1.0 && abs(n.x) > 0.6) {
    vec2 u = vec2(p.z / 1.1, (p.y + 1.0) / 4.0);
    float f = fract(u.y + 0.5);
    float on = step(0.45, hash2(floor(vec2(u.x, u.y + 0.5))));
    vec2 e = vec2(fract(u.x), f);
    c += on * step(0.12, e.x) * step(e.x, 0.88) * step(0.3, f) * step(f, 0.72) *
         mix(vec3(1.0, 0.6, 0.28), vec3(0.55, 0.8, 1.0), step(0.82, hash2(floor(u) + 5.0))) * 0.75 *
         (0.4 + 0.6 * hash2(floor(u * vec2(1, 3))));
  }
  if (m == 2.0 && abs(n.x) > 0.5) c += vec3(1.0, 0.6, 0.3) * 0.5 * smoothstep(0.12, 0.0, abs(every(p.y + 1.0, 4.0)));
  return c;
}

#include station_march
