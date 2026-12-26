#include fragment
#include station_scene

/* A mining outpost's bay, cut into its rock: the ship on the pad lifts, flies
   out of the mouth, and comes home. */

const float STEP = 0.6;
const float GLOW = 0.03;
const float HAZE = 0.006;
const float REACH = 220.0;
const float SKY_HAZE = 0.05;
const float EXPOSURE = 1.15;

void stage(out vec3 from, out vec3 to, out float zoom) {
  from = vec3(-4.0 + 0.8 * sin(clock * 0.05), 0.4, -8.0 + 3.0 * thereAndBack(90.0));
  to = vec3(1.5, 1.6, 30.0);
  zoom = 1.1;
}

/* The ship's round: on the pad, up and about, out, back and down. */
vec3 berth(vec3 p) {
  float t = fract(clock / 54.0 + 0.24);
  float up = smoothstep(0.34, 0.44, t) * (1.0 - smoothstep(0.88, 0.98, t));
  float gone = smoothstep(0.42, 0.66, t) * (1.0 - smoothstep(0.7, 0.92, t));
  gone *= gone;
  vec3 at = mix(vec3(3.0, -1.7, 17.0), vec3(1.0, 1.6, 17.0), up);
  at = mix(at, vec3(-10.0, 8.0, 330.0), gone);
  /* Nose to the viewer on the pad, turned to the mouth as it goes, and
     round again while it is a speck */
  float yaw = mix(3.7, 0.03, smoothstep(0.34, 0.46, t)) + 3.67 * smoothstep(0.66, 0.7, t);
  vec3 q = p - at;
  q.xz *= turn(yaw);
  return q;
}

/* Whether its engines burn. */
float burning() {
  float t = fract(clock / 54.0 + 0.24);
  return smoothstep(0.32, 0.36, t) * (1.0 - smoothstep(0.95, 0.98, t));
}

vec2 solids(vec3 p) {
  float r = length(vec2(p.x * 0.62, p.y - 2.0));
  float c = 8.5 + 1.6 * smoothstep(14.0, 30.0, p.z) - r;
  c = min(c, p.y + 4.0);
  c -= 2.2 * (fbm3(p * 0.22) - 0.45) * smoothstep(-4.2, -2.0, p.y) +
       0.6 * (fbm3(p * 0.9) - 0.5) * smoothstep(-4.2, -3.0, p.y);
  c = max(c, p.z - 34.0);
  vec2 d = vec2(c, 1.0);
  float pad = max(abs(p.y + 3.85) - 0.18, length(p.xz - vec2(3.0, 17.0)) - 6.2);
  d = nearer(d, vec2(pad, 2.0));
  vec3 q = berth(p);
  float s = box(q, vec3(1.1, 0.7, 3.0)) - 0.35;
  s = min(s, box(q - vec3(0.0, 0.8, 1.2), vec3(0.7, 0.35, 1.0)) - 0.25);
  s = min(s, box(vec3(abs(q.x) - 2.2, q.y + 0.1, q.z + 1.4), vec3(1.2, 0.14, 1.1)) - 0.06);
  s = min(s, drum(vec2(abs(q.x) - 3.3, q.y + 0.1), q.z + 1.4, 0.5, 1.7));
  s = min(s, rod(vec3(abs(q.x), q.y, abs(q.z)), vec3(0.8, -0.6, 1.8), vec3(1.4, -2.0, 2.2), 0.1));
  d = nearer(d, vec2(s, 3.0));
  float cr = 1000.0;
  for (int i = 0; i < 5; i++) {
    float k = float(i);
    vec3 b = p - vec3(-9.0 + 1.3 * k * hash1(k), -3.2 + 1.6 * step(2.5, k) * step(k, 3.5), 12.0 + 2.3 * k);
    b.xz *= turn(k * 0.7);
    cr = min(cr, box(b, vec3(0.8)) - 0.05);
  }
  d = nearer(d, vec2(cr, 4.0));
  float ha = box(p - vec3(-12.0, -1.2, 24.0), vec3(3.0, 2.6, 4.0)) - 0.2;
  d = nearer(d, vec2(ha, 5.0));
  float ms = rod(vec3(p.x, p.y, every(p.z - 8.0, 9.0)), vec3(-7.4, -4.0, 0.0), vec3(-7.4, 0.6, 0.0), 0.09);
  ms = max(ms, p.z - 30.0);
  ms = min(ms, rod(p, vec3(11.0, -4.0, 26.0), vec3(11.0, 3.0, 26.0), 0.1));
  return nearer(d, vec2(ms, 4.0));
}

#include station_shade

vec4 glow(vec3 p) {
  float a = length(vec3(p.x + 7.4, p.y - 0.7, every(p.z - 8.0, 9.0)));
  if (p.z > 31.0) a = 9.0;
  float an = atan(p.z - 17.0, p.x - 3.0);
  float r = length(p.xz - vec2(3.0, 17.0));
  float s = mod(an + PI / 8.0, PI / 4.0) - PI / 8.0;
  float b = length(vec3(s * r, r - 6.0, p.y + 3.55));
  /* The pad's lamps chase round while the ship is on the move */
  float chase = pow(0.5 + 0.5 * cos(floor((an + PI / 8.0) / (PI / 4.0)) * PI / 4.0 - clock * 2.4), 4.0);
  float c = length(p - vec3(11.0, 3.1, 26.0));
  vec4 g = vec4(vec3(1.0, 0.66, 0.34) * 1.8, a);
  g = brighter(g, vec4(vec3(0.4, 0.8, 1.0) * mix(0.5, 0.25 + 1.4 * chase, burning()), b));
  g = brighter(g, vec4(vec3(1.0, 0.22, 0.15) * (0.2 + 2.2 * blink(2.2, 0.35, 0.0)), c));
  vec3 q = berth(p);
  return brighter(
      g, vec4(BURN * 2.6 * burning() * flicker(14.0, 4.0), length(vec3(abs(q.x) - 3.3, q.y + 0.1, q.z + 3.3))));
}

vec3 sky(vec3 rd) {
  vec3 c = clouds(rd, vec3(0.13, 0.19, 0.3), vec3(0.22, 0.13, 0.12)) * 1.4 + stars(rd) * 1.5;
  vec4 b = planet(rd, vec3(0.10, 0.16, 1.0), 0.11, normalize(vec3(-0.8, 0.4, -0.3)), vec3(0.5, 0.62, 0.75),
                  vec3(0.6, 0.55, 0.48), 0.0);
  return c * (1.0 - b.a) + b.rgb * 0.9;
}

vec3 haze(vec3 rd, vec3 p) { return vec3(0.035, 0.033, 0.038); }

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  vec3 k = plate(p, n, 0.8);
  vec3 al = vec3(0.2, 0.175, 0.155) * (0.35 + fbm3(p * 0.8));
  if (m == 2.0) al = vec3(0.14, 0.14, 0.15) * (0.6 + 0.5 * k.x) * mix(0.5, 1.0, k.y);
  if (m == 3.0) al = mix(vec3(0.3, 0.29, 0.27), vec3(0.34, 0.15, 0.08), step(0.75, k.z)) * mix(0.4, 1.0, k.y);
  if (m == 4.0) al = vec3(0.26, 0.18, 0.09);
  if (m == 5.0) al = vec3(0.2, 0.2, 0.19) * (0.6 + 0.5 * k.x) * mix(0.5, 1.0, k.y);
  vec3 l = vec3(0.02, 0.02, 0.026) + max(n.z, 0.0) * vec3(0.07, 0.09, 0.13);
  float z = round((p.z - 8.0) / 9.0) * 9.0 + 8.0;
  for (int i = -1; i < 2; i++)
    l += lamp(p, n, vec3(-7.2, 0.7, min(z + 9.0 * float(i), 26.0)), vec3(1.0, 0.62, 0.32) * 1.1, 4.0);
  l += lamp(p, n, vec3(3.0, -3.3, 17.0), vec3(0.4, 0.75, 1.0) * 0.35, 5.0);
  l += lamp(p, n, vec3(11.0, 3.1, 26.0), vec3(1.0, 0.25, 0.15) * blink(2.2, 0.35, 0.0), 3.0);
  vec3 c = al * l * mix(0.3, 1.0, openness(p, n));
  if (m == 5.0) c += windows(vec2(p.x + p.z, p.y) / 1.5, 0.4, 2.0) * vec3(1.0, 0.62, 0.3) * 0.9 * step(abs(n.y), 0.5);
  return c;
}

#include station_march
