#include fragment
#include deferred
#include gamma
#include texturing
#include color
#include math
#include fog
#include draw_block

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

  // Map specular/gloss texture into deferred roughness (bright metal = low roughness,
  // panel seams & grime = matte high roughness) and accentuate panel seam depth.
  float rough = clamp(0.86 - 0.74 * specSample, 0.14, 0.90);
  diff *= mix(0.80, 1.12, specSample);

#if ENABLE_BUMPMAP
  {
    const float bumpStrength = 0.80;
    vec3 tX = texture(texNormal, uvX).xyz * 2.0 - 1.0;
    vec3 tY = texture(texNormal, uvY).xyz * 2.0 - 1.0;
    vec3 tZ = texture(texNormal, uvZ).xyz * 2.0 - 1.0;
    tX.xy *= bumpStrength;
    tY.xy *= bumpStrength;
    tZ.xy *= bumpStrength;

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

    // Subtle overall anodized hull tint so faction/role identity reads across the hull.
    diff = mix(diff, diff * mix(vec3(1.0), paintLin * 2.0 + vec3(0.18), 0.55), 0.22 * weight);

    // Crisp military/aerospace double-stripe livery aligned along hull axes.
    float zCoord = vertPos.z / paintScale + paintPhase;
    float xCoord = abs(vertPos.x) / (paintScale * 0.65) + paintPhase * 0.5;
    float coord = mix(zCoord, xCoord, paintShape);

    float f = fract(coord);
    float primary = smoothstep(0.02, 0.045, f) * (1.0 - smoothstep(0.16, 0.185, f));
    float pinstripe = smoothstep(0.21, 0.225, f) * (1.0 - smoothstep(0.245, 0.26, f));
    float stripeMask = clamp(primary + 0.85 * pinstripe, 0.0, 1.0);

    // Slightly chip/attenuate paint inside dark panel grooves and worn seams.
    float wear = smoothstep(0.12, 0.42, specSample);
    float alpha = stripeMask * weight * mix(0.45, 1.0, wear);

    vec3 paintedDiff = (diff * 0.45 + vec3(0.05)) * (0.35 + 1.65 * paintLin);
    diff = mix(diff, paintedDiff, alpha * 0.88);
    rough = mix(rough, clamp(paintGloss, 0.10, 0.78), alpha);
  }
#endif

  vec3 c = diff;
  c *= 3.0 * radians(360.0);
  c *= uv.x;

  FRAGMENT_CORRECT_DEPTH;

  setAlbedo(c);
  setAlpha(1.0);
  setDepth();
  setNormal(N);
  setRoughness(rough);
  setMaterial(Material_Metal);
}
