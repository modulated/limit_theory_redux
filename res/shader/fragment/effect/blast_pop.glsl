#include blast
// Pop: a small ship's reactor cracks, then goes: one hard white blow
const float BOUND = 2.1;
const float BLOW = 0.22;

float hole() { return 0.0; }

void volume(vec3 p, inout vec3 em, inout float ext) {
  float t = AGE - BLOW;
  if (t <= 0.0) return;
  billow(p, vec3(0.0), t, 0.95, 0.80, SEED, 0.25, 1.25, em, ext);
  float R = 0.25 + 1.75 * (1.0 - exp(-2.3 * t));
  float r = length(p);
  float d = exp(-pow((r - R) / (0.035 + 0.06 * t), 2.0));
  if (d > 0.01) em += vec3(0.18, 0.34, 0.62) * d * smoothstep(0.48, 0.74, turbulence(p * 3.6 / R + SEED)) * exp(-t * 2.0) * 1.6;
}

vec4 glare() { return vec4(0.95, 0.97, 1.0, 11.0 * after(AGE, BLOW, 4.5)); }

vec3 sheen(vec3 ro, vec3 rd, float tm) {
  vec3 c = vec3(0.0), all = vec3(0.0, 1.0, 0.0), s = vec3(0.0);
  s += star(ro, rd, c, 0.07 + 0.05 * sin(AGE * 90.0) * step(AGE, BLOW), tm + 0.3) * vec3(0.8, 0.9, 1.3) * exp(-AGE * 6.0) * 3.0;
  s += streak(ro, rd, c, 0.16, 0.006) * vec3(0.6, 0.8, 1.5) * exp(-AGE * 8.0) * 1.6;
  float t = AGE - BLOW;
  if (t < 0.0) return s;
  s += star(ro, rd, c, 0.20 + 0.40 * exp(-t * 22.0), 99.0) * vec3(0.95, 1.0, 1.15) * exp(-t * 7.0) * 4.5;
  s += streak(ro, rd, c, 0.40, 0.012) * vec3(0.55, 0.75, 1.4) * exp(-t * 5.0) * 2.6;
  vec3 n = normalize(vec3(0.35, 1.0, 0.25) + 0.6 * pick(SEED));
  s += shockRing(ro, rd, tm, c, n, 3.0 * (1.0 - exp(-2.3 * t)), 0.022 + 0.06 * t, vec3(0.75, 0.9, 1.3) * 1.7 * exp(-t * 2.4), SEED);
  s += sparks(ro, rd, tm, c, t, 5.2, 1.1, SEED + 2.0, vec3(2.0, 1.9, 1.8), vec3(1.4, 0.5, 0.1), all, 0.0) * 1.3;
  s += sparks(ro, rd, tm, c, t, 3.6, 1.7, SEED + 5.0, vec3(2.0, 1.6, 1.0), vec3(1.2, 0.3, 0.04), all, 0.0) * 1.2;
  s += sparks(ro, rd, tm, c, t, 2.2, 2.3, SEED + 8.0, vec3(1.8, 1.2, 0.6), vec3(1.0, 0.18, 0.02), all, 0.0);
  return s;
}
#include blast_march
