#include fragment
#include deferred
#include fdm
#include color
#include math
#include fog
#include draw_block
#include fade
#include asteroid_tint

#define scale (drawScale.x)

#group 1
layout(std140) uniform MaterialParams {
  float tintSeed;  // 0..1, AsteroidMotion's phase over 2pi, as the far rock
};
uniform sampler2D texDiffuse;
uniform sampler2D texNormal;
uniform sampler2D texRoughness;

in vec3 objPos;

void main() {
  fadeOut();
  vec3 vn = normalize(vertNormal);
  float fdmLo, fdmHi, fdmT;
  getFDMParams(fdmLo, fdmHi, fdmT);
  vec3 fdmPos = scale * objPos;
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

  vec3 colLo = texture(texDiffuse, uvXLo).xyz * w.x
             + texture(texDiffuse, uvYLo).xyz * w.y
             + texture(texDiffuse, uvZLo).xyz * w.z;
  vec3 colHi = texture(texDiffuse, uvXHi).xyz * w.x
             + texture(texDiffuse, uvYHi).xyz * w.y
             + texture(texDiffuse, uvZHi).xyz * w.z;
  vec3 baseLin = mix(colLo, colHi, fdmT);

  // Whiteout triplanar normal blending in object space (matching metal.glsl)
  // transformed to world space via mWorldIT.
  const float bumpStrength = 1.15;
  vec3 tX = mix(texture(texNormal, uvXLo).xyz, texture(texNormal, uvXHi).xyz, fdmT) * 2.0 - 1.0;
  vec3 tY = mix(texture(texNormal, uvYLo).xyz, texture(texNormal, uvYHi).xyz, fdmT) * 2.0 - 1.0;
  vec3 tZ = mix(texture(texNormal, uvZLo).xyz, texture(texNormal, uvZHi).xyz, fdmT) * 2.0 - 1.0;
  tX.xy *= bumpStrength;
  tY.xy *= bumpStrength;
  tZ.xy *= bumpStrength;

  vec3 nX = vec3(vn.x * max(tX.z, 0.05), vn.y + tX.y, vn.z + tX.x * axisSign.x);
  vec3 nY = vec3(vn.x + tY.x * axisSign.y, vn.y * max(tY.z, 0.05), vn.z + tY.y);
  vec3 nZ = vec3(vn.x + tZ.x * axisSign.z, vn.y + tZ.y, vn.z * max(tZ.z, 0.05));
  vec3 objN = normalize(nX * w.x + nY * w.y + nZ * w.z);
  vec3 N = normalize((mWorldIT * vec4(objN, 0.0)).xyz);

  float roughLo = texture(texRoughness, uvXLo).x * w.x
                + texture(texRoughness, uvYLo).x * w.y
                + texture(texRoughness, uvZLo).x * w.z;
  float roughHi = texture(texRoughness, uvXHi).x * w.x
                + texture(texRoughness, uvYHi).x * w.y
                + texture(texRoughness, uvZHi).x * w.z;
  float roughMap = mix(roughLo, roughHi, fdmT);

  float ao = clamp(uv.x, 0.0, 1.0);
  vec3 c = baseLin * 2.2 * mix(0.25, 1.0, ao);
  c = asteroidTint(tintSeed, objPos, c);

  // Per-asteroid mineral tint (drawUser[0].xyz) and roughness (drawUser[0].w),
  // defaulting to neutral rock if unset (legacy/testbed callers).
  vec3 tint = drawUser[0].xyz;
  if (dot(tint, tint) < 0.0001) {
    tint = vec3(1.0);
  }
  float baseRough = drawUser[0].w > 0.01 ? drawUser[0].w : 1.0;
  float rough = clamp(baseRough + (roughMap - 0.5) * 0.42, 0.25, 1.0);
  c *= mix(tint * 0.72, tint, ao);

  // Brief warm fissure glow along rock crevices during mining fracture bursts.
  float crackGlow = drawUser[1].w;
  if (crackGlow > 0.001) {
    float crevice = pow(1.0 - ao, 1.55);
    c += vec3(2.6, 1.05, 0.32) * crackGlow * crevice;
  }

  FRAGMENT_CORRECT_DEPTH;

  setAlbedo(c);
  setAlpha(1.0);
  setDepth();
  setNormal(N);
  setRoughness(rough);
  setMaterial(Material_Diffuse);
}
