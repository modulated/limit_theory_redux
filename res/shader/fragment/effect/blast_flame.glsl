#include blast
// Fire streaming back off a piece of hull, along the way it came (astern in its
// frame). EXTRA: how long the tail is, in sizes. TINT: white for fire.
const float BOUND = 2.4;

float hole() { return 0.0; }

void volume(vec3 p, inout vec3 em, inout float ext) {
  float back = clamp(-p.x, 0.0, EXTRA);
  float r = length(p + vec3(back, 0.0, 0.0));
  float width = 0.42 + 0.16 * back;
  if (r > width * 2.2) return;
  float n = turbulence(p * 2.4 + vec3(AGE * 3.4, 0.0, SEED * 3.0));
  float fine = N(p * 7.5 + vec3(AGE * 6.0, SEED, 0.0)) - 0.5;
  float d = exp(-r * r / (width * width)) * smoothstep(0.44 + 0.12 * r / width, 0.62 + 0.09 * r / width, n + 0.16 * fine);
  float u = AGE / LIFE;
  d *= smoothstep(EXTRA + 0.3, 0.0, back) * smoothstep(0.0, 0.12, AGE) * (1.0 - smoothstep(0.45, 1.0, u));
  vec3 c = fire(1.02 - back * 0.30 - u * 0.55 + (n - 0.5) * 1.1);
  em += mix(c, TINT * dot(c, vec3(0.45)), step(TINT.g, 0.99)) * d * 3.6;
  ext += d * 2.0 * step(0.99, TINT.g);
}

vec4 glare() { return vec4(0.0); }
vec3 sheen(vec3 ro, vec3 rd, float tm) { return vec3(0.0); }
#include blast_march
