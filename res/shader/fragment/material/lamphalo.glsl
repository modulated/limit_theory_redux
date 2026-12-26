#include fragment
#include draw_block

#group 1
layout(std140) uniform MaterialParams {
  vec3 color0;
  vec3 color1;
  vec3 color2;
  vec3 color3;
  float spread;
};

void main() {
  float r = length(uv);
  if (r >= 1.0) discard;
  vec3 tint = normal.x > 0.5 ? color0 : normal.x < -0.5 ? color1 : normal.y > 0.5 ? color2 : color3;
  float fall = 1.0 - r;
  float glow = 0.55 * fall * fall * fall + 0.65 * pow(fall, 12.0);
  outColor = vec4(tint * glow * vertPos.x, 1.0);
  FRAGMENT_CORRECT_DEPTH;
}
