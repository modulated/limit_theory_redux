#include fragment
#include deferred
#include fdm
#include color
#include math
#include fog
#include dither
#include asteroid_tint


#group 1
uniform sampler2D texDiffuse;
uniform sampler2D texNormal;

in vec3 objPos;
in float vertScale;
flat in float vertFade;
flat in float vertSeed;
flat in vec3 vertTint;
flat in vec3 worldBasisX;
flat in vec3 worldBasisY;
flat in vec3 worldBasisZ;

void main() {
  if (vertFade != 0.0) {
    float n = ditherAt(gl_FragCoord.xy);
    if (vertFade > 0.0 ? n >= vertFade : n < -vertFade) discard;
  }
  vec3 vn = normalize(vertNormal);
  float fdmLo, fdmHi, fdmT;
  getFDMParams(fdmLo, fdmHi, fdmT);
  vec3 fdmPos = vertScale * objPos;
  vec3 w = triplanarWeights();
  vec3 axisSign = step(vec3(0.0), vn) * 2.0 - 1.0;

  vec3 pLo = fdmLo * fdmPos;
  vec3 pHi = fdmHi * fdmPos;
  vec2 uvXLo = vec2(pLo.z * axisSign.x, pLo.y);
  vec2 uvYLo = vec2(pLo.x * axisSign.y, pLo.z);
  vec2 uvZLo = vec2(pLo.x * axisSign.z, pLo.y);
  vec2 uvXHi = vec2(pHi.z * axisSign.x, pHi.y);
  vec2 uvYHi = vec2(pHi.x * axisSign.y, pHi.z);
  vec2 uvZHi = vec2(pHi.x * axisSign.z, pHi.y);

  vec4 diffLo = texture(texDiffuse, uvXLo) * w.x
              + texture(texDiffuse, uvYLo) * w.y
              + texture(texDiffuse, uvZLo) * w.z;
  vec4 diffHi = texture(texDiffuse, uvXHi) * w.x
              + texture(texDiffuse, uvYHi) * w.y
              + texture(texDiffuse, uvZHi) * w.z;
  vec4 diffSample = mix(diffLo, diffHi, fdmT);
  vec3 baseLin = diffSample.xyz;
  float roughMap = diffSample.w;

  // Whiteout triplanar normal blending in object space (matching asteroid.glsl & metal.glsl)
  // transformed to world space via the tumbled per-instance orientation basis.
  const float bumpStrength = 1.15;
  vec2 nXxy = mix(texture(texNormal, uvXLo).xy, texture(texNormal, uvXHi).xy, fdmT) * 2.0 - 1.0;
  vec2 nYxy = mix(texture(texNormal, uvYLo).xy, texture(texNormal, uvYHi).xy, fdmT) * 2.0 - 1.0;
  vec2 nZxy = mix(texture(texNormal, uvZLo).xy, texture(texNormal, uvZHi).xy, fdmT) * 2.0 - 1.0;
  vec3 tX = vec3(nXxy, sqrt(max(1.0 - dot(nXxy, nXxy), 0.0)));
  vec3 tY = vec3(nYxy, sqrt(max(1.0 - dot(nYxy, nYxy), 0.0)));
  vec3 tZ = vec3(nZxy, sqrt(max(1.0 - dot(nZxy, nZxy), 0.0)));
  tX.xy *= bumpStrength;
  tY.xy *= bumpStrength;
  tZ.xy *= bumpStrength;

  vec3 nX = vec3(vn.x * max(tX.z, 0.05), vn.y + tX.y, vn.z + tX.x * axisSign.x);
  vec3 nY = vec3(vn.x + tY.x * axisSign.y, vn.y * max(tY.z, 0.05), vn.z + tY.y);
  vec3 nZ = vec3(vn.x + tZ.x * axisSign.z, vn.y + tZ.y, vn.z * max(tZ.z, 0.05));
  vec3 objN = normalize(nX * w.x + nY * w.y + nZ * w.z);
  vec3 N = normalize(worldBasisX * objN.x + worldBasisY * objN.y + worldBasisZ * objN.z);

  float ao = clamp(uv.x, 0.0, 1.0);
  vec3 c = baseLin * 2.2 * mix(0.25, 1.0, ao);
  c = asteroidTint(vertSeed, objPos, c);
  c *= mix(vertTint * 0.72, vertTint, ao);
  float baseRough = clamp(1.08 - max(vertTint.b, vertTint.r * 0.6) * 0.22, 0.68, 1.0);
  float rough = clamp(baseRough + (roughMap - 0.5) * 0.42, 0.25, 1.0);

  FRAGMENT_CORRECT_DEPTH;

  setAlbedo(c);
  setAlpha(1.0);
  setDepth();
  setNormal(N);
  setRoughness(rough);
  setMaterial(Material_Diffuse);
}
