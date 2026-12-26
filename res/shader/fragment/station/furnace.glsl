#include fragment
#include station_scene

/* The heart of a refinery: a walkway out to the furnace's core, which never
   burns quite the same. */

const float STEP = 0.75;
const float GLOW = 0.05;
const float HAZE = 0.010;
const float REACH = 160.0;
const float SKY_HAZE = 0.4;
const float EXPOSURE = 1.05;

void stage(out vec3 from, out vec3 to, out float zoom) {
  float z = 11.0 * thereAndBack(130.0);
  from = vec3(-1.5 + 0.12 * z, 3.4 + 0.3 * sin(clock * 0.08), 5.0 + z);
  to = vec3(3.0 + 0.1 * z, 2.2, 34.0 + z);
  zoom = 1.15;
}

/* How hot the core is: about 1, breathing. */
float heat() { return 0.9 + 0.12 * sin(clock * 0.9) + 0.35 * (noise3(vec3(clock * 1.7, 2.0, 0.5)) - 0.5); }

/* Someone on the walkway, pacing. */
float person(vec3 p, vec3 at) {
  p -= at;
  float stride = 0.04 * abs(sin(clock * 3.0));
  float d = rod(p, vec3(0.0, 0.1, 0.0), vec3(0.0, 1.0 + stride, 0.0), 0.22);
  return min(d, length(p - vec3(0.0, 1.5 + stride, 0.0)) - 0.2);
}

vec2 solids(vec3 p) {
  vec2 d = vec2(min(min(p.y + 6.0, 18.0 - p.y), 22.0 - abs(p.x)), 1.0);
  vec3 q = p - vec3(5.0, 3.0, 36.0);
  float r = length(q.xy), a = atan(q.y, q.x);
  float w = abs(q.z) - 1.5;
  w = max(w, 8.0 - r);
  d = nearer(d, vec2(w, 1.0));
  /* The ring round the mouth turns */
  float s = mod(a + clock * 0.12 + PI / 16.0, PI / 8.0) - PI / 16.0;
  float ri = box2(vec2(r - 8.6, q.z + 1.8), vec2(0.8, 0.7)) - 0.1;
  ri = min(ri, max(abs(s * r) - 0.5, box2(vec2(r - 9.6, q.z + 1.9), vec2(1.6, 1.0))));
  d = nearer(d, vec2(ri, 2.0));
  for (int i = 0; i < 4; i++) {
    float z = 5.0 + float(i) * 6.0;
    float rr = 7.2 - float(i) * 0.9;
    float t = length(vec2(r - rr, q.z - z)) - 0.5;
    d = nearer(d, vec2(t, 2.0));
  }
  d = nearer(d, vec2(length(q - vec3(0.0, 0.0, 19.0)) - 3.0, 9.0));
  d = nearer(d, vec2(max(12.0 - r, -1.0) + max(0.0, 3.0 - q.z), 1.0));
  float ax = abs(p.x - 5.0);
  float pi = 1000.0;
  for (int i = 0; i < 3; i++) {
    float k = float(i);
    pi = min(pi, max(length(vec2(ax - 12.0 - k * 1.8, p.y + 2.0 - k * 0.4)) - 0.6, p.z - 34.0));
  }
  pi = min(pi, max(length(vec2(ax - 12.6, every(p.z, 8.0))) - 0.45, p.y + 2.0));
  d = nearer(d, vec2(pi, 3.0));
  float ca = box(p - vec3(5.0, -1.8, 18.0), vec3(2.2, 0.15, 17.0));
  ca = min(ca,
           min(length(vec2(abs(p.x - 5.0) - 2.1, p.y + 0.4)), length(vec2(abs(p.x - 5.0) - 2.1, p.y + 1.0))) - 0.06);
  ca = min(ca, max(length(vec2(abs(p.x - 5.0) - 2.1, every(p.z, 2.5))) - 0.06, abs(p.y + 1.0) - 0.7));
  ca = max(ca, p.z - 34.5);
  d = nearer(d, vec2(ca, 3.0));
  float me = person(p, vec3(5.8, -1.7, 24.0 + 6.0 * sin(clock * 0.11)));
  me = min(me, person(p, vec3(4.1, -1.7, 27.0 + 5.0 * sin(clock * 0.09 + 2.0))));
  d = nearer(d, vec2(me, 4.0));
  float hz = every(p.z - 6.0, 10.0);
  d = nearer(
      d, vec2(min(box2(vec2(p.y - 15.0, hz), vec2(0.6)), max(length(vec2(every(p.x, 5.0), hz)) - 0.2, 13.0 - p.y)),
              3.0));
  return d;
}

#include station_shade

vec4 glow(vec3 p) {
  vec3 q = p - vec3(5.0, 3.0, 36.0);
  float c = max(length(q - vec3(0.0, 0.0, 19.0)) - 3.0, 0.0);
  float l = length(vec3(abs(p.x - 5.0) - 9.6, every(p.y, 6.0), every(p.z - 6.0, 10.0)));
  if (p.z > 33.0) l = 9.0;
  return c < l ? vec4(vec3(1.0, 0.45, 0.13) * 3.2 * heat(), c + 0.12) : vec4(vec3(1.0, 0.55, 0.25) * 0.3, l);
}

vec3 sky(vec3 rd) { return vec3(0.05, 0.02, 0.01); }

vec3 haze(vec3 rd, vec3 p) {
  float g = pow(max(dot(rd, normalize(vec3(11.0, 0.0, 59.0))), 0.0), 14.0);
  return mix(vec3(0.028, 0.024, 0.024), vec3(0.22, 0.085, 0.03), g);
}

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  if (m == 9.0) return mix(vec3(2.2, 0.8, 0.2), vec3(4.0, 2.4, 1.1), fbm3(p * 1.4 - vec3(0.0, clock * 0.5, 0.0)));
  vec3 k = plate(p, n, 1.8);
  vec3 al = vec3(0.13, 0.12, 0.12) * (0.6 + 0.6 * k.x) * mix(0.5, 1.0, k.y);
  if (m == 2.0) al = vec3(0.2, 0.17, 0.15);
  if (m == 3.0) al = vec3(0.17, 0.13, 0.1);
  if (m == 4.0) al = vec3(0.03);
  vec3 o_ = vec3(5.0, 3.0, 55.0);
  vec3 l = vec3(0.018, 0.02, 0.026) + lamp(p, n, p.z > 35.0 ? vec3(5.0, 3.0, 52.0) : vec3(5.0, 3.0, 40.0),
                                           vec3(1.0, 0.42, 0.12) * 3.4 * heat(), p.z > 35.0 ? 6.0 : 11.0);
  l += lamp(p, n, vec3(5.0 + sign(p.x - 5.0) * 9.6, round(p.y / 6.0) * 6.0, round((p.z - 6.0) / 10.0) * 10.0 + 6.0),
            vec3(1.0, 0.55, 0.25) * 0.35, 2.4);
  return al * l * mix(0.3, 1.0, openness(p, n));
}

#include station_march
