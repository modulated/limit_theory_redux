#include fragment
#include deferred
#include gamma
#include texturing
#include color
#include math
#include noise
#include fog
#include draw_block
#include fade

#define scale (drawScale.x)

// const vec4 paintAttrib = vec4(0.01, 2.0, 0.5, 0.0);
// const vec4 paintColor = vec4(3.0 * 0.1, 3.0 * 0.6, 3.0 * 1.0, 1.0);

#group 1
layout(std140) uniform MaterialParams {
  vec4 paintAttrib;
  vec4 paintColor;
};
uniform sampler2D texDiffuse;
uniform sampler2D texNormal;
uniform sampler2D texSpec;

#define ENABLE_PAINT 1
#define ENABLE_BUMPMAP 1

void main() {
  fadeOut();
  vec3 vn = normalize(vertNormal);
  vec3 N = normalize(normal);

  // Scale triplanar UVs smoothly across Meridian's entity scales (~0.0005 turrets
  // up to ~0.5 stations) so armor panels tile crisply on every model size.
  float safeScale = max(scale, 0.0001);
  float uvScale = 0.60 * clamp(pow(safeScale / 0.015, 0.22), 0.70, 2.80);
  vec3 uvw = uvScale * vertPos.xyz;

  // Sharp, smooth 3-tap triplanar blend weights (eliminates 45-degree chamfer glitches).
  vec3 an = abs(vn);
  vec3 w = an * an;
  w = w * w;
  w /= max(w.x + w.y + w.z, 1e-5);

  vec2 uvX = uvw.zy;
  vec2 uvY = uvw.xz;
  vec2 uvZ = uvw.xy;

  vec3 diff =
      linear(texture(texDiffuse, uvX).xyz) * w.x
    + linear(texture(texDiffuse, uvY).xyz) * w.y
    + linear(texture(texDiffuse, uvZ).xyz) * w.z;

  float specSample =
      texture(texSpec, uvX).x * w.x
    + texture(texSpec, uvY).x * w.y
    + texture(texSpec, uvZ).x * w.z;

  // Multi-scale procedural hull weathering in object space:
  //   1) Macro carbon grime & warm/slate oxidation patches across large hulls
  //   2) Anisotropic flight-axis scorch / space-dust streaks along Z
  //   3) Subtle per-plate alloy tone variation (individual oxidized armor panels)
  //   4) Fine sandblasted micro-grit grain
  //   5) Localized bare-alloy scuffs & bright ridges that catch crisp star glints
  float macroA = smoothNoise(uvw * 0.55 + vec3(3.1, 1.7, 5.3));
  float macroB = smoothNoise(uvw * 1.65 + vec3(11.4, 7.2, 2.9));
  float grime = smoothstep(0.28, 0.76, macroA * 0.60 + macroB * 0.40);

  float streakNoise = smoothNoise(vec3(uvw.x * 3.0, uvw.y * 3.0, uvw.z * 0.40) + vec3(4.2, 9.1, 1.3));
  float streaks = smoothstep(0.42, 0.84, streakNoise) * (0.40 + 0.60 * grime);

  float plateVar = noise(floor(uvw * 1.35));

  float microGrit = smoothNoise(uvw * 11.5 + vec3(17.3, 23.1, 8.7));
  float fineGrain = smoothNoise(uvw * 24.0 + vec3(5.9, 13.7, 31.2));
  float grit = microGrit * 0.62 + fineGrain * 0.38;

  // Exposed scuffed metal on raised / cleaner patches catches crisp starlight glints
  float scuffRaw = smoothNoise(uvw * 4.6 + vec3(2.4, 19.8, 6.1)) * 0.55
                 + fineGrain * 0.45;
  float scuff = smoothstep(0.58, 0.82, scuffRaw) * smoothstep(0.26, 0.50, specSample) * (1.0 - 0.50 * grime);

  // Gritty weathered aerospace alloy roughness:
  //   - Matte panel seams, carbon soot & streaks: 0.80 - 0.96
  //   - Weathered armor plating:                  0.54 - 0.78
  //   - Exposed bare-alloy scuffs & bevel glints: 0.20 - 0.34
  float seamMask = 1.0 - smoothstep(0.18, 0.36, specSample);
  float rough = clamp(0.94 - 0.58 * specSample, 0.34, 0.95);
  rough += 0.16 * grime + 0.10 * streaks + 0.12 * (grit - 0.5) + 0.08 * seamMask - 0.30 * scuff;
  rough = clamp(rough, 0.20, 0.96);

  // Deepen panel seam occlusion, apply carbon grime + subtle warm oxide shift,
  // per-plate tonal drift, sandblasted grain, and brighter exposed alloy scuffs.
  diff *= mix(0.58, 1.08, specSample);
  diff *= mix(0.88, 1.08, plateVar);
  vec3 grimeTint = mix(vec3(0.64, 0.63, 0.61), vec3(0.76, 0.67, 0.58), macroB);
  diff *= mix(vec3(1.0), grimeTint, grime * 0.68);
  diff *= (1.0 - 0.28 * streaks);
  diff *= (0.88 + 0.24 * grit);
  diff = mix(diff, diff * 1.24 + vec3(0.016, 0.017, 0.019), scuff * 0.72);

#if ENABLE_BUMPMAP
  {
    const float bumpStrength = 1.15;
    vec3 tX = texture(texNormal, uvX).xyz * 2.0 - 1.0;
    vec3 tY = texture(texNormal, uvY).xyz * 2.0 - 1.0;
    vec3 tZ = texture(texNormal, uvZ).xyz * 2.0 - 1.0;
    tX.xy *= bumpStrength;
    tY.xy *= bumpStrength;
    tZ.xy *= bumpStrength;

    // Subtle micro-pitting normal perturbation so starlight breaks across gritty plates.
    float gritBump = (grit - 0.5) * 0.22;
    float gritBump2 = (fineGrain - 0.5) * 0.16;
    tX.xy += vec2(gritBump, gritBump2);
    tY.xy += vec2(gritBump2, -gritBump);
    tZ.xy += vec2(-gritBump, gritBump2);

    // Whiteout triplanar normal blending in object space: zero dFdx/dFdy
    // artifacts on flat polygons and seamless blending across hull chamfers.
    vec3 nX = vec3(vn.x * max(tX.z, 0.05), vn.y + tX.y, vn.z + tX.x);
    vec3 nY = vec3(vn.x + tY.x, vn.y * max(tY.z, 0.05), vn.z + tY.y);
    vec3 nZ = vec3(vn.x + tZ.x, vn.y + tZ.y, vn.z * max(tZ.z, 0.05));
    vec3 objN = normalize(nX * w.x + nY * w.y + nZ * w.z);
    N = normalize((mWorldIT * vec4(objN, 0.0)).xyz);
  }
#endif

#if ENABLE_PAINT
  if (paintColor.w > 0.001 && paintAttrib.y > 0.01) {
    float paintGloss = paintAttrib.x;
    float paintScale = max(paintAttrib.y, 0.1);
    float paintShape = clamp(paintAttrib.z, 0.0, 1.0);
    float paintPhase = paintAttrib.w;
    float weight = clamp(paintColor.w, 0.0, 1.0);

    vec3 paintLin = linear(clamp(paintColor.xyz, vec3(0.0), vec3(1.5)));

    // Subtle overall weathered hull coat so faction/role identity reads across the hull.
    diff = mix(diff, diff * mix(vec3(1.0), paintLin * 1.85 + vec3(0.18), 0.52), 0.22 * weight * (1.0 - 0.35 * grime));

    // Crisp military/aerospace double-stripe livery aligned along hull axes.
    float zCoord = vertPos.z / paintScale + paintPhase;
    float xCoord = abs(vertPos.x) / (paintScale * 0.65) + paintPhase * 0.5;
    float coord = mix(zCoord, xCoord, paintShape);

    float f = fract(coord);
    float primary = smoothstep(0.02, 0.045, f) * (1.0 - smoothstep(0.16, 0.185, f));
    float pinstripe = smoothstep(0.21, 0.225, f) * (1.0 - smoothstep(0.245, 0.26, f));
    float stripeMask = clamp(primary + 0.85 * pinstripe, 0.0, 1.0);

    // Chip and weather paint inside panel grooves, grime patches, and bare-metal scuffs.
    float wear = smoothstep(0.14, 0.46, specSample) * (1.0 - 0.55 * scuff) * (1.0 - 0.30 * grime);
    float alpha = stripeMask * weight * mix(0.30, 1.0, wear);

    vec3 paintedDiff = (diff * 0.48 + vec3(0.04)) * (0.35 + 1.55 * paintLin);
    paintedDiff *= (1.0 - 0.18 * grime);
    diff = mix(diff, paintedDiff, alpha * 0.86);

    // Military satin/matte paint roughness rather than glossy lacquer.
    float paintRough = clamp(paintGloss + 0.22 + 0.14 * grime - 0.10 * scuff, 0.42, 0.90);
    rough = mix(rough, paintRough, alpha);
  }
#endif

  vec3 c = diff;
  c *= 2.85 * radians(360.0);
  c *= uv.x;

  FRAGMENT_CORRECT_DEPTH;

  setAlbedo(c);
  setAlpha(1.0);
  setDepth();
  setNormal(N);
  setRoughness(rough);
  setMaterial(Material_Metal);
}
