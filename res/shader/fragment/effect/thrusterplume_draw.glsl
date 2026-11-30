// An engine's supersonic plasma jet (EnginePlumeSystem), drawn on an axis
// billboard behind the nozzle: uv.y runs 0 at the nozzle to -1 at the tip,
// uv.x runs -1..1 across.
//
// Features:
//   * Supersonic nozzle expansion + standing Mach barrel pinch cells
//   * 2D diamond-shaped Mach shock nodes & faint oblique shock X-chevrons
//   * Advected multi-octave turbulent plasma filaments & shear-layer streaks
//   * Multi-zone thermal palette (white-hot throat & Mach nodes -> engine hue ->
//     cooler ionized outer sheath)
//   * High-energy racing ionization pulses under boost / travel drive
//   * Organic wispy tip dissolution and clean billboard-edge feathering
//
//   drawUser[0]  colour (xyz), alpha (w)
//   drawUser[1]  half-width (x), length (y) -- the vertex stage's size
//   drawUser[2]  throttle (x: 0 idle, 1 full, 1.5 travel drive), seed (y), time (z)
#include fragment
#include math
#include noise

#include draw_block

#define color (drawUser[0].xyz)
#define alpha (drawUser[0].w)
#define throttle (drawUser[2].x)
#define seed (drawUser[2].y)
#define time (drawUser[2].z)

void main() {
  float v = saturate(1.0 + uv.y);     // 1 at the nozzle, 0 at the tip
  float along = 1.0 - v;              // 0 at the nozzle, 1 at the tip
  float tClamped = saturate(throttle);
  float overdrive = saturate((throttle - 1.0) * 2.0);

  // Soft billboard edge & nozzle lip feathering so quad seams never show
  float edgeMask = 1.0 - smoothstep(0.72, 1.0, abs(uv.x));
  float nozzleRamp = smoothstep(0.0, 0.025, along);

  // Flow speed accelerates with throttle and jumps into overdrive under warp
  float flowSpeed = mix(10.0, 24.0, tClamped) + 14.0 * overdrive;

  // Standing supersonic Mach shock cell frequency (stretches at high thrust)
  float machFreq = mix(34.0, 24.0, overdrive);
  float machPhase = along * machFreq;
  float machActive = smoothstep(0.38, 1.0, throttle);

  // Supersonic plume envelope: brief expansion out of the bell, subtle Mach
  // barrel pinches near the nozzle, then tapering to a wispy tail
  float expansion = 0.14 * exp(-pow2((along - 0.07) * 14.0));
  float pinch = 1.0 - 0.14 * machActive * exp(-along * 2.4)
      * pow2(0.5 + 0.5 * cos(machPhase));
  float width = max((mix(0.84, 0.15, pow(max(along, 1e-4), 0.85)) + expansion) * pinch, 0.06);

  // Gentle downstream tail flutter, anchored solidly at the nozzle (along = 0)
  float swayNoise = fSmoothNoise(
      vec2(along * 4.2 - time * (flowSpeed * 0.22), seed * 3.7 + 1.3), 2, 2.0) - 0.5;
  float sway = swayNoise * 0.24 * along * along;
  float u = abs(uv.x - sway) / width;

  // Multi-octave advected plasma turbulence racing downstream
  float nBroad = fSmoothNoise(
      vec2(uv.x * 2.4 + seed * 5.3, along * 5.5 - time * (flowSpeed * 0.34) + seed * 11.1),
      3, 2.0);
  float nFine = fSmoothNoise(
      vec2(uv.x * 5.4 - seed * 2.9, along * 14.5 - time * (flowSpeed * 0.62) + seed * 17.3),
      2, 2.0);
  float turbulence = mix(0.68, 1.34, nBroad) * mix(0.84, 1.18, nFine);

  // High-frequency combustion shimmer & traveling pressure ripples
  float flick = 0.90
      + 0.06 * sin(time * 41.0 + seed * 13.0) * sin(time * 27.0 + seed * 7.0)
      + 0.05 * sin(along * 22.0 - time * 34.0 + seed);

  // 2D Mach shock diamonds & faint oblique shock X-chevrons along the core
  float cellCoord = fract(machPhase / TAU) - 0.5;
  float machFade = smoothstep(0.45, 1.0, throttle)
      * exp(-along * (2.9 - 0.8 * overdrive))
      * smoothstep(0.015, 0.085, along);
  float dDiamond = u * 1.45 + abs(cellCoord) * 2.55;
  float diamondNodes = exp(-pow2(dDiamond * 3.4)) * machFade;
  float shockChevrons = exp(-pow2((u * 1.15 - abs(cellCoord) * 1.55) * 9.0))
      * exp(-u * u * 5.2) * machFade;

  // Multi-layer exhaust structure:
  //   throat   : incandescent pocket right at the nozzle lip
  //   core     : tight white-hot supersonic spine
  //   midJet   : turbulent colored plasma column
  //   shear    : bright plasma filaments along the core/sheath boundary
  //   sheath   : wide cooler ionized outer halo
  float vSafe = max(v, 1e-4);
  float throat = exp(-u * u * 12.0) * exp(-along * 18.0);
  float core = exp(-u * u * 26.0) * exp(-along * (5.0 - 1.7 * tClamped - 1.1 * overdrive));
  float midJet = exp(-u * u * 6.8) * pow(vSafe, 1.12) * mix(0.76, 1.28, nBroad);
  float shear = exp(-pow2((u - 0.36) * 4.8)) * pow(vSafe, 0.88)
      * smoothstep(0.40, 0.88, nFine);
  float sheath = exp(-u * u * 2.3) * pow(vSafe, 1.55) * mix(0.58, 1.38, turbulence);

  // Boost / Travel-drive harmonic ionization rings racing down the jet
  float warpWaveBase = 0.5 + 0.5 * sin(along * 38.0 - time * 44.0 + seed * 4.0);
  float warpWave = pow2(pow3(warpWaveBase));
  float warpRings = overdrive * warpWave * exp(-pow2((u - 0.20) * 5.2)) * pow(vSafe, 0.65);

  // Multi-zone thermal color ramp:
  //   white-hot throat & Mach diamonds -> vibrant engine hue -> cool outer sheath
  vec3 c = color;
  c *= c / max(avg(c), 1e-3);
  vec3 hotCore = mix(c, vec3(1.0, 0.98, 0.95), 0.84);
  vec3 coolSheath = vec3(
      c.r * 0.80 + c.b * 0.24,
      c.g * 0.56,
      c.b * 1.20 + c.r * 0.08);
  vec3 warpTint = mix(c, vec3(0.60, 0.94, 1.0), 0.55);

  vec3 col = sheath * coolSheath * 0.85
      + (midJet * 1.25 + shear * 0.95) * c
      + (core * 2.45 + throat * 2.20 + diamondNodes * 2.60 + shockChevrons * 0.48) * hotCore
      + warpRings * warpTint * 1.85;

  col *= flick * edgeMask * nozzleRamp;

  // Wispy turbulent dissolution toward the tip
  float tipFade = smoothstep(0.0, 0.26 + 0.16 * (1.0 - nBroad), v);
  col *= tipFade;

  outColor = vec4(col * alpha, 1.0);
  FRAGMENT_CORRECT_DEPTH;
}
