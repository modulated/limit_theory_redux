#include fragment
#include station_scene

/* A shipyard's ring dock in open space: three great rings turning slowly
   round a hull in frame, tugs coming and going. */

const float STEP = 0.8;
const float GLOW = 0.03;
const float HAZE = 0.0012;
const float REACH = 500.0;
const float SKY_HAZE = 0.0;
const float EXPOSURE = 1.1;

void stage(out vec3 from, out vec3 to, out float zoom) {
  from = vec3(-30.0 + 7.0 * sin(clock * 0.035), 10.0 + 4.0 * sin(clock * 0.023), -46.0 + 8.0 * thereAndBack(150.0));
  to = vec3(6.0, -1.0, 40.0);
  zoom = 1.35;
}

vec2 turning(vec2 q) { return turn(clock * 0.014) * q; }

vec3 tugOut(vec3 p) { return (p - vec3(-19.0, 24.0, run(-70.0, 330.0, 55.0, 0.2))) / 1.6; }
vec3 tugIn(vec3 p) { return headed(p - vec3(27.0, -19.0, run(330.0, -70.0, 47.0, 0.55)), vec2(0.0, -1.0)) / 1.6; }

float ring(vec3 p, float z, float R0) {
  vec3 q = p;
  q.z -= z;
  q.xy = turning(q.xy);
  float r = length(q.xy), a = atan(q.y, q.x);
  float s = mod(a + PI / 12.0, PI / 6.0) - PI / 6.0 * 0.5;
  float d = box2(vec2(r - R0, q.z), vec2(1.8, 2.2)) - 0.2;
  d = max(d, -box2(vec2(r - R0 - 1.9, q.z), vec2(0.7, 1.2)));
  float seg = max(abs(s * r) - 1.4, box2(vec2(r - R0, q.z), vec2(2.6, 2.9)));
  d = min(d, seg);
  float s2 = mod(a + PI / 4.0, PI / 2.0) - PI / 4.0;
  float arm = max(max(abs(s2 * r) - 0.4, abs(q.z) - 0.5), max(r - R0, 9.0 - r));
  return min(d, arm);
}

vec2 solids(vec3 p) {
  vec2 d = vec2(ring(p, 0.0, 24.0), 1.0);
  d = nearer(d, vec2(ring(p, 34.0, 24.0), 1.0));
  d = nearer(d, vec2(ring(p, 68.0, 24.0), 1.0));
  vec2 at = turning(p.xy);
  float a = mod(atan(at.y, at.x) + PI / 4.0, PI / 2.0) - PI / 4.0;
  float r = length(p.xy);
  float sp = max(box2(vec2(a * r, r - 25.0), vec2(0.8, 0.8)), abs(p.z - 34.0) - 38.0);
  d = nearer(d, vec2(sp, 3.0));
  float z = clamp((p.z + 22.0) / 110.0, 0.0, 1.0);
  float R1 = mix(2.0, 7.0, smoothstep(0.0, 0.4, z)) * mix(1.0, 0.7, smoothstep(0.8, 1.0, z));
  float h = max(length(p.xy * vec2(0.8, 1.15)) - R1, abs(p.z - 33.0) - 55.0);
  float cut = p.z - 30.0 - 3.0 * hash2(floor(p.xy * 0.6));
  float frame =
      max(h + 0.3, min(abs(every(p.z, 3.6)) - 0.25, box2(vec2(every(p.x, 3.0), every(p.y, 3.0)), vec2(0.12))));
  float ship = cut < 0.0 ? h : frame;
  ship = min(ship, frame);
  d = nearer(d, vec2(ship, 2.0));
  d = nearer(d, vec2(max(h + 2.6, -cut), 4.0));
  return nearer(d, vec2(min(shuttle(tugOut(p)), shuttle(tugIn(p))) * 1.6, 2.0));
}

#include station_shade

vec4 glow(vec3 p) {
  float zz = p.z < 17.0 ? 0.0 : p.z < 51.0 ? 34.0 : 68.0;
  vec3 q = p;
  q.z -= zz;
  q.xy = turning(q.xy);
  float r = length(q.xy), a = atan(q.y, q.x);
  float s = mod(a, PI / 6.0) - PI / 12.0;
  float d = length(vec3(s * r, r - 21.6, q.z + 2.4));
  vec4 g = vec4(vec3(1.0, 0.72, 0.42) * 1.1, d);
  g = brighter(g, vec4(ARC * 6.0 * arc(0.0), length(p - vec3(-6.5, 3.4, 36.0))));
  g = brighter(g, vec4(ARC * 6.0 * arc(1.0), length(p - vec3(-7.0, -2.0, 48.0))));
  g = brighter(g, vec4(BURN * 4.0, shuttleFire(tugOut(p)) * 1.6));
  return brighter(g, vec4(BURN * 4.0, shuttleFire(tugIn(p)) * 1.6));
}

#define SUN normalize(vec3(-0.6, 0.5, -0.55))

vec3 sky(vec3 rd) {
  vec3 c = clouds(rd, vec3(0.10, 0.15, 0.25), vec3(0.2, 0.13, 0.13)) * 1.1 + stars(rd) * 1.2;
  vec4 b = planet(rd, vec3(0.55, -0.5, 1.0), 0.42, normalize(vec3(-0.8, 0.55, -0.1)), vec3(0.3, 0.42, 0.55),
                  vec3(0.55, 0.46, 0.38), 0.0);
  return c * (1.0 - b.a) + b.rgb * 0.75;
}

vec3 haze(vec3 rd, vec3 p) { return vec3(0.02, 0.025, 0.035); }

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  vec3 k = plate(p, n, m == 2.0 ? 1.8 : 2.4);
  vec3 al = vec3(0.17, 0.17, 0.18) * (0.6 + 0.6 * k.x) * mix(0.5, 1.0, k.y);
  if (m == 2.0)
    al = p.z < 31.0 || length(p.xy) > 15.0 ? mix(vec3(0.3, 0.29, 0.27), vec3(0.34, 0.16, 0.09), step(0.82, k.z)) *
                                                 (0.5 + 0.6 * k.x) * mix(0.35, 1.0, k.y)
                                           : vec3(0.3, 0.16, 0.08);
  if (m == 3.0) al = vec3(0.3, 0.21, 0.07);
  if (m == 4.0) al = vec3(0.08);
  vec3 l = vec3(0.01, 0.013, 0.02) + max(dot(n, SUN), 0.0) * vec3(0.55, 0.5, 0.43);
  l += lamp(p, n, vec3(-7.5, 4.0, 35.0), ARC * 3.0 * arc(0.0), 3.0);
  float r = length(p.xy);
  l += vec3(1.0, 0.7, 0.4) * 0.10 * smoothstep(24.0, 2.0, abs(r - 22.0));
  vec3 c = al * l * mix(0.3, 1.0, openness(p, n));
  vec2 at = turning(p.xy);
  if (m == 1.0) c += windows(vec2(atan(at.y, at.x) * 17.0, p.z * 0.9), 0.2, 2.0) * vec3(1.0, 0.66, 0.35) * 0.7;
  return c;
}

#include station_march
