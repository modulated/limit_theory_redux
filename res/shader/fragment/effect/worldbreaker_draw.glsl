// The beam of a Worldbreaker (Modules/NPC/Worldbreaker.lua), on a quad along
// its barrel that starts `back` behind the muzzle. While the gun charges there
// is only the glow gathering in the muzzle, and a thread of light down the way
// it is aimed. Then the beam: white, with the warp's violet torn off its edge.
#include fragment
#include math
#include noise
#include draw_block
#include scene_depth

#define charge (drawUser[0].x)   // 0..1 how far it has charged (and it fades with it)
#define beam (drawUser[0].y)     // 0..1 how strong the beam is
#define age (drawUser[0].z)      // seconds since it fired
#define back (drawUser[0].w)
#define size (drawUser[1].xy)
#define bore (drawUser[1].z)
#define seed (drawUser[1].w)

const vec3 WHITE = vec3(1.0, 0.97, 0.94);
const vec3 VIOLET = vec3(0.50, 0.30, 1.0);

void main() {
  vec2 p = vec2(uv.x * size.x, uv.y * size.y - back);
  float x = abs(p.x) / bore;
  float along = p.y / bore;
  float ahead = smoothstep(-0.2, 0.6, along);
  float far = 1.0 - smoothstep(0.80, 1.0, uv.y);

  // The thread it is aimed along
  float aa = max(fwidth(p.x) / bore, 0.0008);
  float thread = exp(-pow2(x / max(0.035, aa * 1.2))) * charge * (1.0 - beam);
  thread *= 0.35 + 0.65 * step(0.45, fract(along * 0.10 - shaderTime * 1.6));

  // The beam: a core that shivers, and what it tears off
  float flow = along * 0.16 - age * 9.0;
  float n = fSmoothNoise(vec2(flow, x * 1.7 + seed), 3, 1.9);
  float fine = fSmoothNoise(vec2(flow * 3.1 + 7.0, x * 4.0 - seed), 2, 2.1);
  float w = 0.72 + 0.10 * sin(age * 31.0) * sin(age * 13.0);
  float core = exp(-pow2(x / (w * 0.55)) * 1.6);
  float body = exp(-pow2(x / w));
  float edge = exp(-pow2((x - w * (1.05 + 0.55 * n)) / 0.24)) * smoothstep(0.35, 0.75, fine);
  float haze = exp(-x * 0.62);
  vec3 em = WHITE * core * 7.0 + mix(VIOLET, WHITE, 0.45) * body * 2.2
      + VIOLET * edge * 3.2 + VIOLET * haze * 0.34;
  em *= beam * ahead * far;
  em += mix(VIOLET, WHITE, 0.5) * thread * ahead * far * 0.9;

  // The light in the muzzle: it draws in as it charges, and blows out as it fires
  float r = length(vec2(x, along));
  float power = max(charge * charge, beam);
  float reach = mix(0.35 + 0.9 * charge, 2.6, beam);
  float glow = exp(-pow2(r / reach)) * 2.6 + exp(-r / (reach * 1.6)) * 0.5;
  float drawn = fract(r * 0.22 + shaderTime * 0.9);
  float rings = exp(-pow2((drawn - 0.5) * 7.0)) * exp(-r * 0.34) * charge * (1.0 - beam) * 0.35;
  em += (mix(VIOLET, WHITE, saturate(0.25 + power * 0.7 - r * 0.12)) * glow * power + VIOLET * rings)
      * (1.0 - smoothstep(0.55, 1.0, abs(uv.x))) * smoothstep(0.0, 4.0, along + back / bore);

  em *= softParticleFade(length(pos - eye), bore * 0.6);
  outColor = vec4(em, 1.0);
  FRAGMENT_CORRECT_DEPTH;
}
