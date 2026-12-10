#include fragment
#include imm
#include ui_fade

#group 3
uniform sampler2D image;

/* Frosted glass: the blurred scene (`image`, sampled at the pixel's place on
   the screen: `uv`) under `imm_color`, which tints it as much as its alpha.
   `imm_p` maps `uv` back onto the quad ([u0, v0, u1, v1]) for the fade;
   `imm_r.w` is how much of the blurred scene replaces the sharp one (frost). */
void main() {
  vec2 local = (uv - imm_p.xy) / (imm_p.zw - imm_p.xy);
  float mask = ui_fade_mask(local);
  vec3 blurred = texture(image, uv).rgb;
  /* A touch darker and less saturated, so light text reads on any scene. */
  float l = dot(blurred, vec3(0.2126, 0.7152, 0.0722));
  blurred = mix(vec3(l), blurred, 0.75) * 0.82;
  vec3 c = mix(blurred, imm_color.rgb, imm_color.a);
  /* Outside the frost the panel is its plain translucent colour. */
  float frost = imm_r.w;
  float a = mix(imm_color.a, 1.0, frost) * mask;
  vec3 rgb = mix(imm_color.rgb, c, frost);
  outColor = vec4(rgb, a);
}
