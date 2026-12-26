#include blast
// Warp breach: a capital's drive chamber cracks and draws the hull in, then lets
// go: a disc of what it took runs out from the equator, a jet from each pole
const float BOUND = 2.7;
const float FULL = 1.7; // Config.weapons.deathBlast.warp
const float SHUT = 2.15;
const float TILT = 0.35; // the disc's lean from the hull's deck

float hole() {
  float t = AGE - SHUT;
  if (t > 0.0) return 0.085 * (1.0 - smoothstep(1.6, 2.5, t));
  // (against the hull's own size: it is seen being taken)
  return 0.36 * HULL * smoothstep(0.35, FULL, AGE) * (1.0 - smoothstep(FULL, SHUT, AGE) * 0.75);
}

void volume(vec3 p, inout vec3 em, inout float ext) {
  p.xy = turned(p.xy, TILT);
  float rr = length(p.xz), a = atan(p.z, p.x), t = AGE - SHUT;
  if (t < 0.0) {
    // Streams of it winding in
    if (AGE < 0.3) return;
    float k = smoothstep(0.3, FULL, AGE), H = hole(), th = 0.035 + 0.05 * rr;
    float d = exp(-p.y * p.y / (th * th)) * smoothstep(H * 0.9, H * 1.25, rr) * (1.0 - smoothstep(0.3, 0.45 + 1.2 * k, rr));
    if (d < 0.004) return;
    float w = a + 7.0 / (rr + 0.35) + AGE * 4.0;
    float n = N(vec3(cos(w) * 2.6, sin(w) * 2.6, rr * 3.0 + AGE * 3.0));
    em += mix(vec3(0.75, 0.9, 1.9), vec3(0.55, 0.16, 1.2), smoothstep(0.2, 1.0, rr)) * d * smoothstep(0.3, 0.75, n) * 2.6 * k;
    return;
  }
  float R = 0.25 + 2.45 * (1.0 - exp(-1.15 * t));
  float x = rr / R;
  if (x > 1.2) return;
  float inner = R * (0.10 + 0.62 * smoothstep(0.1, 2.4, t));
  float th = 0.022 + 0.055 * rr * (0.4 + 0.6 * x);
  float y = (p.y - 0.05 * sin(a * 3.0 + rr * 4.0 - t * 3.0) * x) / th;
  if (abs(y) > 2.6) return;
  float an = a + 4.5 / (rr + 0.4) - t * 2.2 / (rr + 0.5);
  float n = N(vec3(cos(an) * 3.2, sin(an) * 3.2, rr * 5.0 - t * 3.5));
  float n2 = turbulence(vec3(cos(an) * 2.0 + p.x * 2.5, p.z * 2.5, rr * 7.0 - t * 5.0));
  float d = exp(-y * y) * (1.0 - smoothstep(0.86, 1.04, x + (n2 - 0.5) * 0.22)) * smoothstep(inner * 0.75, inner * 1.2, rr);
  float strands = smoothstep(0.28, 0.72, n) * (0.35 + 1.25 * smoothstep(0.4, 0.68, n2));
  float front = exp(-pow((x - 0.92) / 0.07, 2.0));
  float towards = pow(1.0 - 0.42 * p.z / max(rr, 1e-3), 2.2); // the side coming at the eye is brighter
  vec3 c = mix(vec3(1.5, 1.55, 2.1), vec3(0.72, 0.26, 1.55), smoothstep(0.12, 0.62, x + t * 0.10));
  c = mix(c, vec3(0.16, 0.75, 0.95), smoothstep(0.62, 0.98, x));
  em += c * d * (strands * 2.1 + front * 1.5) * towards * (5.2 * exp(-t * 0.95) + 0.25 * exp(-t * 0.3));
  ext += d * strands * 1.2 * exp(-t * 0.8);
}

vec4 glare() { return vec4(0.65, 0.6, 1.7, 6.0 * after(AGE, SHUT, 2.0)); }

vec3 sheen(vec3 ro, vec3 rd, float tm) {
  vec3 s = vec3(0.0), c = vec3(0.0);
  float t = AGE - SHUT, H = hole(), z = -dot(ro, rd), b = length(ro + rd * z);
  float seen = z > 0.0 && z - H < tm + 0.02 ? 1.0 : 0.0;
  if (t < 0.0) {
    // The light bent round it
    return vec3(0.75, 0.8, 1.7) * exp(-pow((b - H * 1.04) / max(0.013, gPixel * z), 2.0)) * 1.7 * smoothstep(0.3, 1.0, AGE) * seen;
  }
  vec3 ax = vec3(-sin(TILT), cos(TILT), 0.0);
  float on = smoothstep(0.0, 0.10, t) * (1.0 - smoothstep(1.5, 2.7, t)), L = 0.3 + 4.2 * (1.0 - exp(-3.4 * t));
  s += star(ro, rd, c, 0.16 + 0.45 * exp(-t * 18.0), 99.0) * vec3(0.88, 0.92, 1.3) * (exp(-t * 5.0) * 4.5 + 0.35 * on);
  s += streak(ro, rd, c, 0.42, 0.012) * vec3(0.55, 0.6, 1.5) * exp(-t * 4.0) * 2.2;
  if (on > 0.0) {
    s += jet(ro, rd, tm, c, ax, t, L, 0.075, vec3(1.25, 1.4, 2.1), vec3(0.42, 0.28, 1.5)) * on * 1.25;
    s += jet(ro, rd, tm, c, -ax, t, L, 0.075, vec3(1.25, 1.4, 2.1), vec3(0.42, 0.28, 1.5)) * on * 1.25;
  }
  s += shockRing(ro, rd, tm, c, ax, 3.6 * (1.0 - exp(-1.35 * t)), 0.03 + 0.05 * t, vec3(0.6, 0.85, 1.6) * 1.5 * exp(-t * 1.7), SEED);
  s += vec3(0.9, 0.95, 1.8) * exp(-pow((b - 0.10) / max(0.012, gPixel * z), 2.0)) * 1.6
     * (1.0 - smoothstep(1.6, 2.3, t)) * smoothstep(0.25, 0.6, t) * seen;
  s += sparks(ro, rd, tm, c, t, 3.0, 1.6, SEED + 9.0, vec3(1.5, 1.6, 2.4), vec3(0.5, 0.1, 1.0), ax, 0.0) * 0.8;
  return s;
}
#include blast_march
