// Draw-block variant of missiletail.glsl for scene passes: the color (xyz) and
// alpha (w) come from drawUser[0] of the group-2 DrawBlock.
#include fragment
#include math

#include draw_block
#include scene_depth

#define color (drawUser[0].xyz)
#define alpha (drawUser[0].w)
#define size (drawUser[1].xy)

void main() {
  float u = max(0.0, abs(uv.x) - 0.008);
  float v = saturate(1.0 + uv.y);
  float plume = exp(-sqrt(160.0 * u)) * v;
  float taper = exp(-7.0 * (1.0 - v));
  vec3 hot = mix(color, vec3(1.0, 0.55, 0.18), 0.35);
  hot *= hot / avg(hot);
  float fragDist = length(pos - eye);
  float depthFade = softParticleFade(fragDist, size.x * 0.5);
  outColor = vec4(5.0 * plume * taper * alpha * depthFade * hot, 1.0);
  FRAGMENT_CORRECT_DEPTH;
}
