#include fragment
#include station_scene

/* A pirate hideout in a dead ship: a village along its keel, holes in the
   plating open to the stars, lanterns wandering. */

const float STEP = 0.65;
const float GLOW = 0.02;
const float HAZE = 0.010;
const float REACH = 220.0;
const float SKY_HAZE = 0.3;
const float EXPOSURE = 1.2;

void stage(out vec3 from, out vec3 to, out float zoom) {
  float z = 9.0 * thereAndBack(130.0);
  from = vec3(-1.6 + 0.8 * sin(clock * 0.05), 0.4, -1.0 + z);
  to = vec3(0.8, 2.4, 40.0 + z);
  zoom = 0.95;
}

/* A lantern someone is carrying along the deck. */
vec3 lantern(float i) {
  return vec3(3.2 * sin(i * 2.6 + clock * 0.07), -3.6 + 0.06 * abs(sin(clock * 3.0 + i)),
              run(8.0, 64.0, 58.0, i * 0.4));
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

float hole(vec3 p) {
  float d = 1000.0;
  float torn = 4.4 * (fbm3(p * 0.5) - 0.5);
  for (int i = 0; i < 4; i++) {
    float k = float(i);
    vec3 c = vec3((mod(k, 2.0) * 2.0 - 1.0) * 9.0, 9.0 + 2.0 * hash1(k), 16.0 + 17.0 * k);
    d = min(d, length((p - c) * vec3(1.0, 1.0, 0.75)) - 5.2 - torn);
  }
  return d;
}

vec2 solids(vec3 p) {
  float r = length(vec2(p.x, (p.y - 4.0) * 0.78));
  float open = 1000.0;
  if (r > 7.0) open = hole(p);
  vec2 d = vec2(max(12.4 - r, -open), 1.0);
  float z = every(p.z, 6.0);
  float rb = max(abs(r - 11.8) - 0.9, abs(z) - 0.35);
  rb = max(rb, -(open + 1.2));
  d = nearer(d, vec2(rb, 3.0));
  float kl = box2(vec2(p.x, p.y - 13.6), vec2(1.0, 0.9));
  d = nearer(d, vec2(kl, 3.0));
  float fl = abs(p.y + 5.0) - 0.25;
  d = nearer(d, vec2(fl, 2.0));
  float s = 1000.0;
  for (int i = 0; i < 6; i++) {
    float k = float(i);
    float sd = mod(k, 2.0) * 2.0 - 1.0;
    vec3 q = p - vec3(sd * (7.6 - 0.6 * hash1(k)), -3.1 + 3.7 * step(1.5, mod(k, 4.0)), 13.0 + 8.5 * k);
    q.xz *= turn(sd * 0.12);
    s = min(s, box(q, vec3(2.4, 1.6, 2.8)) - 0.08);
    s = min(s, box(q - vec3(-sd * 2.8, 1.5, 0.0), vec3(1.0, 0.07, 2.6)));
  }
  d = nearer(d, vec2(s, 4.0));
  float c = 1000.0;
  for (int i = 0; i < 4; i++) {
    float k = float(i);
    c = min(c, rod(p, vec3(-6.0 + 3.0 * hash1(k + 3.0), 13.0, 10.0 + 13.0 * k),
                   vec3(-5.0 + 9.0 * hash1(k), 3.0 + 4.0 * hash1(k + 7.0), 12.0 + 13.0 * k), 0.09));
  }
  return nearer(d, vec2(c, 5.0));
}

#include station_shade

vec4 glow(vec3 p) {
  vec2 a = vec2(1000.0, 0.0);
  for (int i = 0; i < 4; i++) {
    float k = float(i);
    vec2 s = bulbs(p, vec3(-8.0, 3.0 + hash1(k) * 2.0, 12.0 + 11.0 * k),
                   vec3(8.0, 3.4 + hash1(k + 5.0) * 2.0, 17.0 + 11.0 * k), 13.0, 1.5);
    if (s.x < a.x) a = s + vec2(0.0, k * 15.0);
  }
  vec4 g = vec4(bulb(a.y), a.x);
  g = brighter(g, vec4(vec3(1.0, 0.38, 0.1) * 3.0 * flicker(5.0, 1.0),
                       length((p - vec3(0.6, -4.2, 27.0)) * vec3(1.0, 0.6, 1.0))));
  for (int i = 0; i < 2; i++) g = brighter(g, vec4(vec3(1.0, 0.75, 0.4) * 1.2, length(p - lantern(float(i)))));
  return g;
}

vec3 sky(vec3 rd) {
  return stars(rd) * 2.0 + clouds(rd, vec3(0.2, 0.32, 0.5), vec3(0.25, 0.15, 0.25)) * 2.0 + vec3(0.05, 0.07, 0.11);
}

vec3 haze(vec3 rd, vec3 p) { return vec3(0.04, 0.036, 0.042); }

vec3 surface(vec3 p, vec3 n, vec3 rd, float m) {
  vec3 k = plate(p, n, m == 4.0 ? 0.8 : 1.8);
  vec3 al = vec3(0.16, 0.14, 0.13) * (0.4 + 0.6 * k.x) * mix(0.4, 1.0, k.y) * (0.5 + fbm3(p * 0.7));
  if (m == 3.0) al = vec3(0.17, 0.12, 0.09) * (0.5 + fbm3(p));
  if (m == 4.0) al = mix(vec3(0.2, 0.13, 0.09), vec3(0.12, 0.17, 0.17), step(0.5, k.z)) * (0.5 + 0.8 * k.x);
  if (m == 5.0) al = vec3(0.06);
  vec3 l = vec3(0.02, 0.02, 0.026);
  l += lamp(p, n, vec3(0.6, -3.8, 27.0), vec3(1.0, 0.42, 0.14) * 2.6 * flicker(5.0, 1.0), 4.0);
  for (int i = 0; i < 4; i++) {
    float j = float(i);
    l += lamp(p, n, vec3(-3.0, 2.6, 13.6 + 11.0 * j), vec3(1.0, 0.55, 0.26) * 0.7, 3.5) +
         lamp(p, n, vec3(4.0, 2.9, 15.5 + 11.0 * j), vec3(1.0, 0.5, 0.26) * 0.6, 3.5);
    vec3 h = vec3((mod(j, 2.0) * 2.0 - 1.0) * 9.0, 10.0, 16.0 + 17.0 * j);
    l += lamp(p, n, h, vec3(0.4, 0.6, 0.95) * 1.1, 5.0);
  }
  vec3 c = al * l * mix(0.3, 1.0, openness(p, n));
  if (m == 4.0)
    c += windows(vec2(p.x + p.z, p.y + 0.4) / 1.2, 0.3, 6.0) * vec3(1.0, 0.56, 0.22) * 0.9 * step(abs(n.y), 0.4);
  return c;
}

#include station_march
