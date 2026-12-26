#include blast
// Rolling breach: the last of a run of blasts bursts the hull along its length
const float BOUND = 2.5;

float hole() { return 0.0; }

void volume(vec3 p, inout vec3 em, inout float ext) {
  billow(p, vec3(0.1, 0.0, 0.0), AGE, 1.7, 1.05, SEED + 9.0, 0.5, 1.2, em, ext);
  billow(p, vec3(-0.7, 0.05, 0.0), AGE - 0.06, 1.4, 0.62, SEED + 13.0, 0.5, 1.1, em, ext);
  billow(p, vec3(0.75, 0.0, 0.05), AGE - 0.11, 1.3, 0.52, SEED + 17.0, 0.5, 1.1, em, ext);
}

vec4 glare() { return vec4(1.0, 0.62, 0.3, 8.0 * after(AGE, 0.0, 2.4)); }

vec3 sheen(vec3 ro, vec3 rd, float tm) {
  vec3 c = vec3(0.1, 0.0, 0.0), all = vec3(0.0, 1.0, 0.0);
  vec3 s = star(ro, rd, c, 0.26 + 0.25 * exp(-AGE * 18.0), 99.0) * vec3(1.0, 0.93, 0.8) * exp(-AGE * 5.0) * 4.0;
  s += streak(ro, rd, c, 0.38, 0.012) * vec3(1.4, 0.9, 0.5) * exp(-AGE * 4.5) * 1.8;
  s += shockRing(ro, rd, tm, c, normalize(vec3(1.0, 0.22, 0.12)), 2.7 * (1.0 - exp(-1.5 * AGE)), 0.04 + 0.07 * AGE,
                 vec3(1.0, 0.6, 0.28) * 1.4 * exp(-AGE * 1.7), SEED + 3.0);
  s += sparks(ro, rd, tm, c, AGE, 4.0, 1.6, SEED + 4.0, vec3(1.8, 1.4, 0.9), vec3(1.1, 0.28, 0.04), all, 0.0) * 1.1;
  s += sparks(ro, rd, tm, c, AGE, 2.0, 2.6, SEED + 6.0, vec3(1.6, 1.1, 0.6), vec3(1.0, 0.18, 0.02), all, 0.0);
  return s;
}
#include blast_march
