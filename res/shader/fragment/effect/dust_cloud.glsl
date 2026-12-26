// Dust clouds (see vertex/dust_cloud.glsl): Legacy's billows, lit by the star
// and the sky behind them, so they take the system's colour.
#include fragment
#include gamma
#include math

#include draw_block
#include scene_depth
#group 3
uniform sampler2D billow; // after scene_depth: input 1

#define cell (drawUser[0].w)
#define tint (drawUser[3].xyz)

in float fade;

void main() {
  if (fade <= 0.001) discard;
  float a = texture(billow, 0.5 + 0.5 * uv).x * fade;
  // (soft where a hull or a rock stands in it)
  a *= softParticleFade(length(pos - eye), cell * 0.08);
  vec3 ray = normalize(pos - eye);
  float envMaxLod = log2(max(float(textureSize(envMap, 0).x), 1.0));
  vec3 sky = linear(textureLod(envMap, ray, max(envMaxLod - 5.0, 0.0)).xyz);
  // The star's light through it: brightest looking towards the star
  float toStar = max(dot(ray, starDir), 0.0);
  vec3 lit = tint * starColor * (0.35 + 1.65 * toStar * toStar * toStar);
  outColor = vec4(sky + lit, clamp(a, 0.0, 1.0));
  FRAGMENT_CORRECT_DEPTH;
}
