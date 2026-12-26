#include blast
// One charge going off on a hull: a billow, a flash and sparks thrown outwards
// (to the bow of its frame). EXTRA: how long it goes on burning there, seconds.
const float BOUND = 1.9;

float hole() { return 0.0; }

void volume(vec3 p, inout vec3 em, inout float ext) {
  vec3 at = vec3(0.45 * min(AGE, 1.0), 0.0, 0.0);
  billow(p, at, AGE, min(LIFE, 1.0 + 0.5 * EXTRA), 0.85, SEED, 0.6, 1.1, em, ext);
  if (EXTRA > 0.0 && AGE > 0.35) {
    // The flames lean out of the hole
    vec3 q = (p - vec3(0.25, 0.0, 0.0)) * vec3(0.55, 1.0, 1.0);
    float f = exp(-dot(q, q) * 9.0) * smoothstep(0.42, 0.68, turbulence(p * 4.2 - vec3(AGE * 1.9, 0.0, SEED)));
    f *= smoothstep(0.35, 0.8, AGE) * (1.0 - smoothstep(EXTRA, EXTRA + 0.6, AGE));
    em += fire(0.80 - 0.25 * p.x) * f * 5.0;
    ext += f * 3.5;
  }
}

vec4 glare() { return vec4(1.0, 0.7, 0.4, 5.0 * after(AGE, 0.0, 6.0)); }

vec3 sheen(vec3 ro, vec3 rd, float tm) {
  vec3 out3 = TINT * star(ro, rd, vec3(0.05, 0.0, 0.0), 0.10 + 0.30 * exp(-AGE * 16.0), tm) * exp(-AGE * 11.0) * 3.4;
  vec3 aim = vec3(1.0, 0.0, 0.0);
  out3 += sparks(ro, rd, tm, vec3(0.0), AGE, 6.5, 0.9, SEED, vec3(1.7, 1.4, 0.9), vec3(1.0, 0.28, 0.05), aim, 0.55);
  return out3;
}
#include blast_march
