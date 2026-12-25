// What the three rift looks share (effect/rift_pane.glsl, rift_undertow.glsl,
// rift_window.glsl): the draw-block contract, noise, the sky seen through a
// bent ray, and the remnant crystals.
//
// Each look is a solid thing in space, worked out per ray from the rift's own
// frame, so it holds up from every side. Lengths are in rift sizes; the vertex
// stage (billboard/explosion_draw.glsl) covers a sphere of 2.25 of them.
//
// Draw-block contract: drawUser[0] = (time, seed, restless 0..1, strength
// 0..1), drawUser[1] = (origin.xyz, size), drawUser[2] = (camera up.xyz, crust
// left 0..1), drawUser[3] = (long axis.x, churn, long axis.z, flash 0..1).
// Origin is camera-relative; the long axis always has y > 0, so x and z give it.
//
// `churn` is the seconds gone by, each counted as far as the rift was awake
// then. Whatever quickens as it wakes runs on time and churn: a speed taken
// from `restless` and multiplied by the time would leap each time it stirred.

#define time (drawUser[0].x)
#define seed (drawUser[0].y)
#define restless (drawUser[0].z)
#define strength (drawUser[0].w)
#define origin (drawUser[1].xyz)
#define size (drawUser[1].w)
#define crust (drawUser[2].w)
#define churn (drawUser[3].y)
#define axis (vec3(drawUser[3].x, sqrt(max(1.0 - drawUser[3].x * drawUser[3].x - drawUser[3].z * drawUser[3].z, 0.0)), drawUser[3].z))
#define flash (drawUser[3].w)

const float RIFT_BOUND = 2.2;
const vec3 RIFT_VIOLET = vec3(0.55, 0.45, 1.0);

float hash11(float p) {
  p = fract(p * 0.1031);
  p *= p + 33.33;
  p *= p + p;
  return fract(p);
}

float hash13(vec3 p) {
  p = fract(p * 0.1031);
  p += dot(p, p.zyx + 31.32);
  return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
  p = fract(p * vec3(0.1031, 0.1030, 0.0973));
  p += dot(p, p.yxz + 33.33);
  return fract((p.xxy + p.yxx) * p.zyx);
}

float vnoise(vec3 p) {
  vec3 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x),
                 mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
             mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x),
                 mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
  return 0.55 * vnoise(p) + 0.29 * vnoise(p * 2.03 + 11.3) + 0.16 * vnoise(p * 4.1 + 5.7);
}

float fbm2(vec3 p) {
  return 0.65 * vnoise(p) + 0.35 * vnoise(p * 2.03 + 11.3);
}

// Stars in direction d. The sky map holds none (they are drawn on their own),
// so a bent piece of sky brings its own along.
float riftStars(vec3 d, float scale, float share) {
  vec3 i = floor(d * scale);
  float s = 0.0;
  for (int x = -1; x <= 1; x++)
    for (int y = -1; y <= 1; y++)
      for (int z = -1; z <= 1; z++) {
        vec3 c = i + vec3(x, y, z);
        vec3 h = hash33(c);
        if (h.x > share) continue;
        float a = length(cross(normalize(c + 0.2 + 0.6 * hash33(c + 7.0)), d)) * scale;
        s += exp(-a * a * 110.0) * h.y * h.y * h.y * h.y;
      }
  return s;
}

// The sky a ray leaving along d would see
vec3 riftSky(vec3 d) {
  vec3 c = min(linear(textureLod(envMap, d, 0.0).xyz), vec3(2.0));
  return c + vec3(0.85, 0.90, 1.0) * riftStars(d, 80.0, 0.05) * 0.8;
}

// How it beats, 0..1: quicker the more it is awake
float riftBeat() {
  return pow(0.5 + 0.5 * sin(time * 1.1 + churn * 2.6 + seed), 3.0);
}

// How much of crystal `i` of `count` is left, 0..1: they go one by one, each
// shrinking away, as the crust is taken
float riftLeft(int i, int count) {
  return clamp(float(count) * crust - float(i), 0.0, 1.0);
}

// The rift's own frame: its long axis is y
mat3 riftFrame() {
  vec3 v = normalize(axis);
  vec3 u = normalize(cross(v, abs(v.x) < 0.8 ? vec3(1, 0, 0) : vec3(0, 0, 1)));
  return mat3(u, v, cross(u, v));
}

// One remnant crystal, six-sided and pointed at both ends: where a ray enters
// it (or -1), and the face it meets. `c` centre, `a` long axis, `l` half
// length, `r` half width
float riftCrystal(vec3 ro, vec3 rd, vec3 c, vec3 a, float l, float r, out vec3 n) {
  n = vec3(0.0);
  vec3 o = ro - c;
  float b = dot(o, rd);
  if (dot(o, o) - b * b > l * l) return -1.0;
  vec3 u = normalize(cross(a, abs(a.z) < 0.8 ? vec3(0.31, 0.2, 0.93) : vec3(1.0, 0.0, 0.0)));
  vec3 w = cross(a, u);
  float tn = -1e9, tf = 1e9;
  float k = r / l;
  for (int i = 0; i < 9; i++) {
    float an = float(i % 3) * 1.0471976 + 0.3;
    vec3 s = u * cos(an) + w * sin(an);
    float h = r;
    if (i >= 3) {
      s = normalize(s + a * (i < 6 ? k : -k) * 1.6);
      h = r * 1.55 / sqrt(1.0 + 2.56 * k * k) * (0.92 + 0.08 * float(i % 3));
    }
    float d = dot(s, rd), e = dot(s, o);
    d = abs(d) < 1e-5 ? 1e-5 : d;
    float t1 = (-e - h) / d, t2 = (-e + h) / d;
    if (min(t1, t2) > tn) {
      tn = min(t1, t2);
      n = d > 0.0 ? -s : s;
    }
    tf = min(tf, max(t1, t2));
  }
  return tn < tf && tn > 0.0 ? tn : -1.0;
}

// Its colour at p: dark stone, the system's star on it, and the rift's light
vec3 riftCrystalColor(vec3 p, vec3 n, vec3 rd, vec3 sun, vec3 light) {
  float g = vnoise(p * 23.0);
  vec3 stone = mix(vec3(0.020, 0.018, 0.030), vec3(0.12, 0.10, 0.16), g);
  float spec = pow(max(dot(n, normalize(sun - rd)), 0.0), 60.0);
  float d2 = dot(p, p);
  float toward = max(dot(n, -p) / sqrt(d2 + 1e-4), 0.0) + 0.25;
  float rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
  return starColor * (stone * max(dot(n, sun), 0.0) * 4.0 + spec * 0.6)
       + light * (stone * toward * 3.0 / (0.15 + d2) + 0.12 * rim / (0.25 + d2)) + stone * 0.12;
}

// Colour `c` laid over what is behind with cover `a`, as straight alpha
vec4 riftOut(vec3 c, float a, float reach) {
  float burst = flash * exp(-reach * 2.2) * smoothstep(RIFT_BOUND, 0.4, reach);
  c += (RIFT_VIOLET * 0.4 + 0.6) * burst * 2.2;
  a = clamp(a + burst, 0.0, 1.0);
  float s = smoothstep(0.0, 0.6, strength);
  return vec4(c / max(a, 0.02), a * s);
}
