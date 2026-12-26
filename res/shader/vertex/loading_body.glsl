#include common
#include view_block
#include vertex_base

/* The square a loading screen's star or planet is drawn in
   (`UI/LoadingBodies.lua`): the built-in unit quad put at `bodyQuad`, in UI
   pixels. `bodyAt` is the place in the square in the body's radii from its
   centre, y up; what the body looks like goes on to the fragment shader. */

out vec2 bodyAt;
flat out vec4 bodyLook;
flat out vec4 bodyLight;
flat out vec4 bodyMisc;

#group 2
layout(std140) uniform Params {
  vec4 bodyQuad;  // xy: the centre in pixels, z: the radius in pixels, w: how many radii the square reaches
  vec4 look;      // x: the kind, y: the seed, z: the tilt, w: the spin (a star: x: its heat)
  vec4 light;     // xyz: toward the light, w: 1 with a ring
  vec4 misc;      // x: the time, y: the opacity
};

void main() {
  uv = vertex_uv;
  vec2 corner = 2.0 * vertex_position.xy - 1.0;
  bodyAt = vec2(corner.x, -corner.y) * bodyQuad.w;
  bodyLook = look;
  bodyLight = light;
  bodyMisc = vec4(misc.xy, 1.0 / max(bodyQuad.z, 1.0), bodyQuad.w);
  vec2 at = bodyQuad.xy + corner * bodyQuad.z * bodyQuad.w;
  gl_Position = mProjUI * (mWorldViewUI * vec4(at, 0.0, 1.0));
}
