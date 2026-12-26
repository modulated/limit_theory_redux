#include fragment
#include station_scene

/* A mining outpost's window on its rocks, turning slowly in the dark; a
   miner's ship goes by now and then. */

const float STEP = 0.85;
const float GLOW = 0.01;
const float HAZE = 0.0004;
const float REACH = 420.0;
const float SKY_HAZE = 0.0;
const float EXPOSURE = 1.15;

void stage(out vec3 from, out vec3 to, out float zoom) {
  from = vec3(0.35 * sin(clock * 0.06), 0.06 * sin(clock * 0.17), -4.6 + 0.5 * thereAndBack(70.0));
  to = vec3(0.35, 0.12, 6.0);
  zoom = 1.25;
}

vec3 miner(vec3 p) { return headed(p - vec3(run(-75.0, 95.0, 46.0, 0.42), 5.0, 57.0), vec2(1.0, 0.0)); }
vec3 hauler(vec3 p) { return headed(p - vec3(run(190.0, -190.0, 90.0, 0.1), 22.0, 190.0), vec2(-1.0, 0.0)) / 3.0; }

float rock(vec3 p, vec3 c, float r) {
  vec3 q = p - c;
  q.xz *= turn(clock * 0.12 / sqrt(r));
  float d = length(q * vec3(1.0, 1.25, 0.9)) - r;
  if (d > r * 0.7) return d - r * 0.25;
  return d + r * (0.55 * (fbm3(q / r * 1.3 + c) - 0.5) + 0.1 * (fbm3(q / r * 5.0) - 0.5));
}

vec2 solids(vec3 p) {
  vec2 d = vec2(1000.0, 0.0);
  if (p.z < 9.0) {
    float w = abs(p.z) - 0.45;
    vec2 q = abs(p.xy - vec2(0.0, 0.35));
    float hole = max(max(q.x - 4.3, q.y - 1.75), (q.x + q.y) - 5.3);
    w = max(w, -hole);
    float fr = max(abs(hole) - 0.12, abs(p.z + 0.45) - 0.1);
    float mu = max(abs(q.x - 1.55) - 0.09, abs(p.z) - 0.22);
    mu = max(mu, q.y - 2.0);
    w = min(w, min(fr, mu));
    d = vec2(w, 1.0);
    float sh = box(p - vec3(0.0, -2.05, -0.9), vec3(6.0, 0.12, 0.75)) - 0.03;
    d = nearer(d, vec2(sh, 2.0));
    float it = drum((p - vec3(-2.6, 0.0, -1.0)).xz, p.y + 1.74, 0.16, 0.2);
    it = min(it, box(p - vec3(2.35, -1.78, -1.0), vec3(0.5, 0.14, 0.3)) - 0.02);
    it = min(it, box(p - vec3(2.35, -1.6, -1.0), vec3(0.42, 0.05, 0.25)) - 0.02);
    it = min(it, rod(p, vec3(-3.6, -1.95, -0.9), vec3(-3.6, -0.9, -0.9), 0.03));
    it = min(it, rod(p, vec3(-3.6, -0.9, -0.9), vec3(-3.1, -0.6, -1.0), 0.03));
    it = min(it, max(abs(length((p - vec3(-3.0, -0.7, -1.0))) - 0.24) - 0.02, p.y + 0.7));
    d = nearer(d, vec2(it, 3.0));
    float pi = length(vec2(p.y - 2.45, p.z + 0.7)) - 0.1;
    pi = min(pi, length(vec2(p.y - 2.7, p.z + 0.75)) - 0.07);
    pi = min(pi, length(vec2(p.x - 5.0, p.z + 0.7)) - 0.1);
    d = nearer(d, vec2(pi, 3.0));
    if (p.z < 1.0) return d;
  }
  float r = rock(p, vec3(26.0, -9.0, 62.0), 13.0);
  r = min(r, rock(p, vec3(-34.0, 6.0, 120.0), 11.0));
  r = min(r, rock(p, vec3(8.0, 17.0, 160.0), 7.0));
  r = min(r, rock(p, vec3(-15.0, -13.0, 80.0), 5.0));
  r = min(r, rock(p, vec3(-60.0, -20.0, 230.0), 16.0));
  r = min(r, rock(p, vec3(52.0, 22.0, 250.0), 9.0));
  r = min(r, rock(p, vec3(-9.0, 9.0, 200.0), 4.0));
  r = min(r, min(shuttle(miner(p)), shuttle(hauler(p)) * 3.0));
  return nearer(d, vec2(r, 5.0));
}

#include station_shade

vec4 glow(vec3 p) {
  float a = length(p - vec3(-3.0, -0.78, -1.0));
  vec4 g = vec4(vec3(1.0, 0.6, 0.28) * 2.6 * flicker(2.0, 3.0), a);
  g = brighter(g, vec4(BURN * 3.0, shuttleFire(miner(p))));
  return brighter(g, vec4(TAIL * 5.0, shuttleFire(hauler(p)) * 3.0));
}

#define SUN normalize(vec3(-0.8, 0.35, 0.25))

vec3 sky(vec3 rd) {
  vec3 c = clouds(rd, vec3(0.10, 0.16, 0.24), vec3(0.18, 0.12, 0.10)) * 1.2 + stars(rd) * 1.3;
  vec4 b = planet(rd, vec3(-0.32, 0.17, 1.0), 0.16, normalize(vec3(-0.85, 0.3, -0.35)), vec3(0.62, 0.5, 0.36),
                  vec3(0.33, 0.27, 0.26), 1.0);
  return c * (1.0 - b.a) + b.rgb * 0.8;
}

vec3 haze(vec3 rd, vec3 p) { return vec3(0.02, 0.025, 0.035); }

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  if (m == 5.0) {
    float l = max(dot(n, SUN), 0.0);
    return vec3(0.3, 0.25, 0.21) * (0.5 + fbm3(p * 0.6)) *
           (l * 1.5 * vec3(1.0, 0.9, 0.75) + vec3(0.012, 0.016, 0.024));
  }
  vec3 k = plate(p, n, 0.55);
  vec3 al = vec3(0.17, 0.165, 0.155) * (0.7 + 0.5 * k.x) * mix(0.5, 1.0, k.y) * (0.55 + 0.8 * fbm3(p * 3.0));
  if (m == 2.0) al = vec3(0.17, 0.11, 0.07) * (0.6 + 0.8 * fbm3(p * vec3(1.0, 8.0, 8.0)));
  if (m == 3.0) al = vec3(0.2, 0.19, 0.18);
  vec3 l = vec3(0.01, 0.013, 0.018);
  l += lamp(p, n, vec3(-3.0, -0.85, -1.0), vec3(1.0, 0.6, 0.3) * 1.5 * flicker(2.0, 3.0), 1.0);
  l += max(n.z * 0.5 + n.y * 0.5 + 0.1, 0.0) * vec3(0.05, 0.07, 0.10);
  vec3 c = al * l * mix(0.4, 1.0, openness(p, n));
  if (m == 3.0 && p.x > 1.9 && p.x < 2.9 && p.y < -1.4 && p.y > -1.9 && n.y > 0.5)
    c += vec3(0.2, 0.9, 0.7) * step(0.6, hash2(floor(p.xz * vec2(16.0, 24.0)))) * 0.35;
  return c;
}

#include station_march
