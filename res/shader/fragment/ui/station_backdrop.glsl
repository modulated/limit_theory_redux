#include fragment

/* What lies behind the docked screen (`UI/StationScene.lua`): on the front
   page the view itself, dark under the list on the left; behind a tab plain
   dark with a breath of the view's colours, the view showing through only in
   the strip along the top. */

#group 2
layout(std140) uniform Params {
  vec4 look; /* the window's size in design pixels, 0 front page .. 1 a tab, how strong the colours are */
  vec4 base; /* the plain dark, and how strong the strip is */
};

#group 3
uniform sampler2D view;
uniform sampler2D colors;

vec3 screened(vec3 a, vec3 b) { return 1.0 - (1.0 - a) * (1.0 - b); }

void main() {
  vec2 at = vec2(uv.x, 1.0 - uv.y) * look.xy; /* design pixels from the top left */

  vec3 front = textureLod(view, uv, 0.0).xyz;
  front *= 1.0 - 0.93 * clamp(1.35 - at.x / 620.0, 0.0, 1.0);
  front *= 1.0 - 0.5 * clamp((at.y - look.y + 220.0) / 220.0, 0.0, 1.0);
  /* and under the buttons in the corner */
  front *= 1.0 - 0.7 * smoothstep(look.x - 560.0, look.x - 330.0, at.x) * smoothstep(look.y - 190.0, look.y - 110.0, at.y);

  vec3 tab = screened(base.xyz, textureLod(colors, uv, 0.0).xyz * look.w);
  float strip = clamp(1.0 - (at.y - 60.0) / 84.0, 0.0, 1.0);
  if (strip > 0.0) {
    vec3 through = textureLod(view, vec2(uv.x, 1.0 - (at.y + look.y * 0.37) / look.y), 0.0).xyz;
    /* fainter at both ends, where the header has its text */
    float middle = smoothstep(480.0, 760.0, at.x) * smoothstep(480.0, 760.0, look.x - at.x);
    tab = screened(tab, through * strip * base.w * mix(0.3, 1.0, middle));
  }

  vec3 c = mix(front, tab, look.z);
  /* Under a step of the screen's own colours, so the slow slopes do not band */
  c += (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0;
  outColor = vec4(c, 1.0);
}
