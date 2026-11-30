#include filter
#include math
#include noise

// Travel drive post-process (RenderCoreSystem:travelDrive):
// Gravitational space-time lensing distortion (depth-guarded so the player's
// ship stays sharp), a deep warp-tunnel vignette framed by flowing polar
// slipstream currents and metric wavefronts, and a subtle noise-broken
// refractive horizon caustic — with zero chromatic aberration.
#group 2
layout(std140) uniform Params {
    float intensity;    // 0-1: overall effect strength (ramps up/down)
    float driveSpeed;   // current travel drive multiplier
    float time;         // seconds
    float aspect;       // screen width / height
    vec2 ringCenter;    // warp focal point on screen, in uv (0..1)
    float ringRadius;   // horizon radius as a share of screen height
    float flash;        // blink on entry/exit: bright snap + shockwave ripple
    float ringDistance; // game units from the camera to the warp plane
};
#group 3
uniform sampler2D depthBuffer;  // distance from the camera (slot 1; `src` is slot 0)

void main() {
  vec2 dir = uv - ringCenter;
  vec2 dirA = vec2(dir.x * aspect, dir.y);
  float dist = length(dirA);
  vec2 unitDir = dirA / max(dist, 1e-4);

  // Normalized screen-edge radius for vignette framing (0 at center, ~1 at corners)
  vec2 screenD = (uv - vec2(0.5)) * vec2(aspect, 1.0);
  float screenR = length(screenD) / length(vec2(0.5 * aspect, 0.5));

  // Phase split: charge-up (inward pinch) vs active warp (outward tunnel & lensing)
  float activeT = saturate((driveSpeed - 1.5) / 40.0);
  float chargeT = intensity * (1.0 - activeT);
  float warpT = intensity * activeT;

  // Seamless 360-degree polar flow coordinates (unitDir avoids atan seam at -X)
  float logDist = log(max(dist, 0.035));
  float flowSpeed = mix(2.2, 6.8, activeT);

  float flowBroad = fSmoothNoise(
      vec3(unitDir * 2.8, logDist * 2.4 - time * (flowSpeed * 0.55)), 3, 2.0);
  float flowFine = fSmoothNoise(
      vec3(unitDir * 8.5, logDist * 4.2 - time * (flowSpeed * 1.15) + 7.3), 2, 2.0);
  float streakNoise = fSmoothNoise(
      vec3(unitDir * 20.0, logDist * 1.6 - time * (flowSpeed * 1.65) + 19.1), 2, 2.0);

  // Organic breathing horizon radius (never a rigid uniform circle)
  float horizonWobble = (flowBroad - 0.5) * 0.14 + 0.04 * sin(time * 2.6);
  float horizonR = max(ringRadius * (1.0 + horizonWobble), 0.04);

  // Depth guard: objects closer than the warp plane (the player's ship) stay
  // completely sharp and undistorted; background space behind it bends freely.
  float safeRingDist = max(ringDistance, 0.01);
  float sceneDistance = texture(depthBuffer, uv).r;
  float behindMask = (sceneDistance <= 0.0)
      ? 1.0
      : smoothstep(0.95 * safeRingDist, safeRingDist, sceneDistance);

  // --- 1. Gravitational lensing & relativistic space distortion (no RGB split) ---
  // Einstein-ring lensing deflection around the warp horizon + harmonic metric ripples
  float lensWidth = max(horizonR * 0.44, 0.052);
  float lensBand = exp(-pow2((dist - horizonR) / lensWidth));
  float metricRipple = sin(logDist * 20.0 - time * 10.5 + flowBroad * 4.2);

  // Expanding shockwave ring crest on warp entry/exit
  float shockR = 0.22 + (1.0 - flash) * 0.62;
  float shockBand = exp(-pow2((dist - shockR) * 9.0));

  // Peripheral barrel tunnel pull bending outer space inward/back into the slipstream
  float periphStart = min(horizonR * 0.85, 0.50);
  float periphPull = smoothstep(periphStart, 0.92, dist) * warpT;
  float radialShift =
      -0.042 * chargeT * exp(-dist * 2.8)                                           // inward gravity-well pinch while charging
      + 0.040 * (intensity * 0.55 + warpT * 0.45) * lensBand * (0.60 + 0.40 * flowBroad) // Einstein lensing deflection
      + 0.068 * periphPull * (0.68 + 0.32 * metricRipple)                           // dramatic peripheral barrel warp
      + 0.058 * flash * shockBand;                                                  // crisp exit shockwave refraction

  // Tangential spacetime shear / vortex ripple in the lensing band & outer tunnel
  vec2 tangent = vec2(-unitDir.y, unitDir.x);
  float swirlShift =
      (flowBroad - 0.5) * 0.028 * (lensBand * intensity + periphPull * 0.95)
      + (flowFine - 0.5) * 0.012 * periphPull;

  vec2 uvOffsetA = unitDir * radialShift + tangent * swirlShift;
  vec2 warpedUv = clamp(uv - vec2(uvOffsetA.x / max(aspect, 0.1), uvOffsetA.y),
                        vec2(0.001), vec2(0.999));

  // Prevent background distortion from sampling onto the foreground ship silhouette
  float warpedDepth = texture(depthBuffer, warpedUv).r;
  float warpedBehind = (warpedDepth <= 0.0)
      ? 1.0
      : smoothstep(0.95 * safeRingDist, safeRingDist, warpedDepth);
  vec2 finalUv = mix(uv, warpedUv, behindMask * warpedBehind);

  vec3 scene = texture(src, finalUv).xyz;

  // Depth-guarded 3-tap peripheral radial motion stretch (unified RGB UVs —
  // zero chromatic aberration; uniform branch for WGSL/Vulkan safety)
  if (warpT > 0.001) {
    vec2 echoStep = vec2(unitDir.x / max(aspect, 0.1), unitDir.y) * (0.019 * periphPull);
    vec2 uvE1 = clamp(finalUv - echoStep, vec2(0.001), vec2(0.999));
    vec2 uvE2 = clamp(finalUv - echoStep * 2.1, vec2(0.001), vec2(0.999));
    vec2 uvE3 = clamp(finalUv - echoStep * 3.3, vec2(0.001), vec2(0.999));
    float dE1 = texture(depthBuffer, uvE1).r;
    float dE2 = texture(depthBuffer, uvE2).r;
    float dE3 = texture(depthBuffer, uvE3).r;
    float m1 = (dE1 <= 0.0) ? 1.0 : smoothstep(0.95 * safeRingDist, safeRingDist, dE1);
    float m2 = (dE2 <= 0.0) ? 1.0 : smoothstep(0.95 * safeRingDist, safeRingDist, dE2);
    float m3 = (dE3 <= 0.0) ? 1.0 : smoothstep(0.95 * safeRingDist, safeRingDist, dE3);
    vec3 s1 = texture(src, mix(finalUv, uvE1, behindMask * m1)).xyz;
    vec3 s2 = texture(src, mix(finalUv, uvE2, behindMask * m2)).xyz;
    vec3 s3 = texture(src, mix(finalUv, uvE3, behindMask * m3)).xyz;
    vec3 stretched = scene * 0.40 + s1 * 0.28 + s2 * 0.20 + s3 * 0.12;
    scene = mix(scene, stretched, 0.72 * periphPull * behindMask);
  }

  // --- 2. Deep cinematic warp-tunnel vignette (frames view, keeps center crisp) ---
  float vigStart = mix(0.46, 0.30, activeT);
  float vigMask = smoothstep(vigStart, 1.04, screenR);
  // Organic flowing edge modulation so the vignette breathes with spacetime currents
  float vigFlow = smoothstep(vigStart - 0.06, 1.00, screenR + (flowBroad - 0.5) * 0.22);
  float vigOuter = smoothstep(0.62, 1.12, screenR + (flowBroad - 0.5) * 0.14);
  // Rich dark tunnel framing at the corners without lifting black levels
  float darken = 1.0 - (0.42 * chargeT + 0.72 * warpT) * vigFlow;
  // Subtle cool-indigo atmospheric tint baked into the shadowed vignette
  vec3 vigTint = mix(vec3(1.0), vec3(0.76, 0.88, 1.06), vigFlow * (0.45 * chargeT + 0.75 * warpT));
  scene = scene * darken * vigTint;

  // --- 3. Flowing peripheral slipstream currents & metric wavefronts ---
  float rimStart = clamp(horizonR * 1.05, 0.18, 0.52);
  float rimZone = smoothstep(rimStart, 0.76, dist) * vigMask;
  // Peak slipstream energy along the mid-to-outer vignette, fading slightly at extreme corners
  float tunnelBand = rimZone * (1.0 - 0.35 * vigOuter);

  // Sculpted slipstream ribbons rushing past the vignette walls
  float ribbonA = pow2(smoothstep(0.40, 0.86, flowBroad)) * mix(0.60, 1.35, flowFine);
  float ribbonB = pow3(smoothstep(0.44, 0.90, flowFine));
  // Concentric spacetime compression waves pulsing through the outer tunnel
  float wavePulse = pow3(0.5 + 0.5 * sin(logDist * 14.0 - time * 8.0 + flowBroad * 3.0));
  float metricWaves = wavePulse * smoothstep(0.30, 0.92, screenR) * (0.35 + 0.65 * flowBroad);

  // Crisp outer hyperspace star-slip filaments streaking along the tunnel periphery
  float streakStart = clamp(horizonR * 1.10, 0.20, 0.48);
  float fineStreaks = pow2(smoothstep(0.56, 0.92, streakNoise))
      * smoothstep(streakStart, 0.72, dist)
      * (1.0 - smoothstep(0.92, 1.22, screenR));

  // --- 4. Delicate noise-broken refractive horizon caustic (no solid blue disc) ---
  // Organic shimmering lensing rim around the distortion horizon
  float causticThickness = mix(28.0, 44.0, activeT);
  float causticRing = exp(-pow2((dist - horizonR) * causticThickness));
  float causticBreakup = smoothstep(0.34, 0.86, flowFine) * (0.40 + 0.60 * flowBroad);
  float caustic = causticRing * causticBreakup * (0.52 * chargeT + 0.20 * warpT) * behindMask;

  // Inward converging gravity-well filaments during charge-up
  float chargeFilaments = pow2(smoothstep(0.52, 0.90, streakNoise))
      * (1.0 - smoothstep(horizonR * 0.92, horizonR * 2.8, dist))
      * smoothstep(horizonR * 0.60, horizonR * 1.08, dist)
      * chargeT * 0.55 * behindMask;

  // --- 5. Cohesive non-aberrated warp palette ---
  vec3 deepTunnel = vec3(0.03, 0.08, 0.20);
  vec3 slipstream = mix(vec3(0.18, 0.48, 0.92), vec3(0.30, 0.74, 1.00), activeT);
  vec3 causticCol = vec3(0.74, 0.92, 1.00);

  vec3 overlay = vec3(0.0);
  // Subtle moody indigo depth only in the mid-vignette (corners stay rich and dark)
  overlay += deepTunnel * vigFlow * (1.0 - 0.55 * vigOuter) * (0.22 * chargeT + 0.42 * warpT);
  // High-contrast slipstream clouds & metric compression wavefronts inside the vignette
  overlay += slipstream * (ribbonA * 0.42 + ribbonB * 0.26 + metricWaves * 0.24) * tunnelBand * (0.40 * chargeT + 1.05 * warpT);
  // Crisp outer hyperspace filaments (occluded cleanly behind the player's ship)
  overlay += causticCol * fineStreaks * 0.52 * warpT * behindMask;
  // Subtle organic lensing caustic & charge-up energy wisps
  overlay += causticCol * (caustic + chargeFilaments);

  // Entry/exit snap: sharp refractive shockwave crest + controlled radial bloom (no milky washout)
  float shockCrest = shockBand * (0.55 + 0.45 * flowFine) * behindMask;
  overlay += vec3(0.76, 0.92, 1.00) * flash * (0.52 * shockCrest + 0.34 * exp(-4.8 * dist));

  outColor = vec4(saturate(scene + overlay), 1.0);
}
