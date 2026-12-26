#include blast
// Hub blast: a station's middle goes, and its blast throws the rest outwards
const float BOUND = 3.0;

float hole() { return 0.0; }

void volume(vec3 p, inout vec3 em, inout float ext) {
  billow(p, vec3(0.0, 0.05, 0.0), AGE, 3.0, 1.95, SEED, 0.6, 1.25, em, ext);
}

vec4 glare() { return vec4(1.0, 0.62, 0.32, 16.0 * after(AGE, 0.0, 1.9)); }

vec3 sheen(vec3 ro, vec3 rd, float tm) {
  vec3 c = vec3(0.0, 0.05, 0.0), all = vec3(0.0, 1.0, 0.0);
  vec3 s = star(ro, rd, c, 0.36 + 0.45 * exp(-AGE * 15.0), 99.0) * vec3(1.0, 0.95, 0.85) * exp(-AGE * 3.8) * 4.8;
  s += streak(ro, rd, c, 0.45, 0.013) * vec3(1.4, 0.9, 0.5) * exp(-AGE * 3.6) * 2.2;
  float on = smoothstep(0.0, 0.08, AGE) * (1.0 - smoothstep(0.5, 1.3, AGE)) * 0.8;
  if (on > 0.0) {
    float L = 0.2 + 2.6 * (1.0 - exp(-3.0 * AGE));
    s += jet(ro, rd, tm, vec3(0.0, 0.5, 0.0), vec3(0.04, 0.999, 0.02), AGE, L, 0.13, vec3(1.8, 1.3, 0.75), vec3(1.3, 0.42, 0.08)) * on;
    s += jet(ro, rd, tm, vec3(0.0, -0.5, 0.0), vec3(0.04, -0.999, 0.02), AGE, L, 0.13, vec3(1.8, 1.3, 0.75), vec3(1.3, 0.42, 0.08)) * on;
  }
  s += shockRing(ro, rd, tm, vec3(0.0), normalize(vec3(0.06, 1.0, 0.05)), 5.0 * (1.0 - exp(-1.5 * AGE)), 0.05 + 0.09 * AGE,
                 vec3(1.1, 0.85, 0.6) * 1.6 * exp(-AGE * 1.5), SEED + 5.0);
  s += sparks(ro, rd, tm, c, AGE, 5.0, 1.9, SEED + 14.0, vec3(1.9, 1.6, 1.1), vec3(1.2, 0.35, 0.05), all, 0.0) * 1.2;
  s += sparks(ro, rd, tm, c, AGE, 3.2, 2.4, SEED + 4.0, vec3(1.8, 1.4, 0.8), vec3(1.0, 0.22, 0.03), all, 0.0);
  s += sparks(ro, rd, tm, c, AGE, 1.6, 3.2, SEED + 15.0, vec3(1.7, 1.1, 0.5), vec3(1.0, 0.16, 0.02), all, 0.0);
  return s;
}
#include blast_march
