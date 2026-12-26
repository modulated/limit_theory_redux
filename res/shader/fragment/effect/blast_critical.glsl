#include blast
// Core critical: light breaks out through the plates, one white moment, then two
// crossed rings and a thinning shell
const float BOUND = 2.9;
const float BLOW = 2.1; // Config.weapons.deathBlast.critical

float hole() { return 0.0; }

void volume(vec3 p, inout vec3 em, inout float ext) {
  float t = AGE - BLOW, r = length(p);
  if (t < 0.0) {
    float k = smoothstep(0.4, BLOW, AGE), rays = 0.0;
    vec3 d = p / max(r, 1e-3);
    for (int i = 0; i < 14; i++) {
      float f = float(i);
      vec3 a = normalize(pick(f * 3.7 + 11.0 + SEED) + 1e-3);
      a.xz = turned(a.xz, AGE * 0.12);
      float beam = smoothstep(0.9965, 0.9998, dot(d, a));
      if (beam > 0.0) rays += beam * (0.6 + 0.6 * N(p * 4.0 - a * AGE * 3.0)) * smoothstep(f / 15.0, f / 15.0 + 0.15, k);
    }
    em += vec3(1.2, 1.05, 0.75) * rays * exp(-r * 1.1) * (1.0 - smoothstep(1.2, 2.7, r)) * 5.0 * smoothstep(0.05, 0.25, r);
    return;
  }
  billow(p, vec3(0.0), t, 1.5, 0.75, SEED + 3.0, 0.1, 1.2, em, ext);
  float R = 0.2 + 1.7 * (1.0 - exp(-1.5 * t)), q = r / R;
  if (q > 1.5) return;
  float n = turbulence(p * 2.6 / R + 2.0 + SEED), n2 = turbulence(p * 6.2 / R + 5.0);
  float d = smoothstep(1.15, 0.8, q + (n - 0.5) * 0.7) * smoothstep(0.1, 0.75, q)
          * smoothstep(0.40 + 0.06 * t, 0.66 + 0.04 * t, n2 + 0.45 * (n - 0.5));
  em += mix(fire(1.35 - t * 0.42 - 0.35 * q) * 0.6, vec3(0.35, 0.55, 1.2) * exp(-t), 0.35 * smoothstep(0.4, 0.65, n))
      * d * 1.7 * exp(-t * 0.85);
}

vec4 glare() { return vec4(1.0, 0.92, 0.75, 12.0 * after(AGE, BLOW, 1.7)); }

vec3 sheen(vec3 ro, vec3 rd, float tm) {
  float t = AGE - BLOW;
  if (t < 0.0) {
    float k = smoothstep(0.8, BLOW, AGE), z = max(-dot(ro, rd), 0.0);
    vec3 d = ro + rd * z;
    return vec3(1.1, 1.0, 0.75) / (1.0 + dot(d, d) * 12.0) * k * k * 0.8;
  }
  vec3 c = vec3(0.0);
  vec3 s = star(ro, rd, c, 0.55, 99.0) * vec3(1.0, 0.97, 0.9) * exp(-t * 3.2) * 5.0;
  s += shockRing(ro, rd, tm, c, normalize(vec3(0.25, 1.0, 0.12)), 4.2 * (1.0 - exp(-0.75 * t)), 0.05 + 0.08 * t,
                 vec3(0.7, 0.9, 1.35) * 1.9 * exp(-t), SEED + 2.0);
  s += shockRing(ro, rd, tm, c, normalize(vec3(1.0, 0.35, -0.35)), 3.0 * (1.0 - exp(-0.75 * t)), 0.04 + 0.06 * t,
                 vec3(1.2, 0.8, 0.45) * 1.4 * exp(-t * 1.25), SEED + 8.0);
  s += shockShell(ro, rd, tm, 2.8 * (1.0 - exp(-1.2 * t)), 0.025, vec3(0.7, 0.8, 1.1) * 0.9 * exp(-t * 1.4));
  s += sparks(ro, rd, tm, c, t, 3.4, 2.6, SEED + 4.0, vec3(1.6, 1.5, 1.3), vec3(1.0, 0.25, 0.05), vec3(0.0, 1.0, 0.0), 0.0);
  return s;
}
#include blast_march
