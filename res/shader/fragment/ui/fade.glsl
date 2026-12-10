#include fragment
#include imm
#include ui_fade

/* A flat background in `imm_color`, fading out from one edge (`ui_fade`):
   a backdrop panel when there is no blurred scene to put behind it. */
void main() {
  outColor = vec4(imm_color.rgb, imm_color.a * ui_fade_mask(uv));
}
