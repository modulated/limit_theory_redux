/* A glow round each lamp: a quad that faces the eye, `uv` its corner times its
   half size, drawn a little nearer than the lamp and never smaller than a
   couple of pixels, so a far lamp stays a steady point of light. */
#include vertex_scene

#group 1
layout(std140) uniform MaterialParams {
  vec3 color0;
  vec3 color1;
  vec3 color2;
  vec3 color3;
  float spread;
};

out vec3 objPos;

void main() {
  VS_BEGIN
  normal = vertex_normal;
  objPos = vertex_position;
  vec4 c = mView * (mWorld * vec4(vertex_position, 1.0));
  float dist = max(length(c.xyz), 1e-6);
  float size = abs(vertex_uv.x) * spread * drawScale.x;
  float least = dist * 2.2 * 2.0 / (mProj[1][1] * ubo_viewport.w);
  float grown = max(size, least);
  uv = sign(vertex_uv);
  c.xyz -= c.xyz / dist * min(size, dist * 0.35);
  c.xy += sign(vertex_uv) * grown;
  // As bright in all, spread over more
  vertPos = vec3(clamp(size / grown, 0.12, 1.0), 0.0, 0.0);
  pos = (mViewInv * c).xyz;
  gl_Position = mProj * c;
  VS_END
}
