// Draw-block variant of pulsehead.glsl for scene passes: the color (xyz) and
// alpha (w) come from drawUser[0] of the group-2 DrawBlock.
#include fragment
#include color
#include math
#include draw_block
#include scene_depth

#define color (drawUser[0].xyz)
#define alpha (drawUser[0].w)
#define size (drawUser[1].x)

void main() {
  float r = length(uv);
  float a = 0.0;
  a += exp(-sqrt(256.0 * r));
  a += exp(-sqrt(128.0 * r));
  a *= 4.0;
  vec3 c = color;
  c *= c / max(avg(c), 1e-3);
  float fragDist = length(pos - eye);
  float depthFade = softParticleFade(fragDist, size * 0.25);
  outColor = vec4(a * alpha * depthFade * c, 1.0);
  FRAGMENT_CORRECT_DEPTH;
}
