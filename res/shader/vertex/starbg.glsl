/* --- Starfield Far-Plane Projection ------------------------------------------
    Projects starfield quads to the camera's far plane and evaluates per-star
    twinkle once per vertex (all four quad vertices share the same star color
    in `vertex_normal`).

    Requires:
      * An active camera
----------------------------------------------------------------------------- */

#include vertex
#include math
#include hash

// A star's own slow flicker, about 1: its rate and moment from its colour,
// which no two stars share. Whole turns an hour, where shaderTime wraps
float twinkle(vec3 c) {
  vec3 h = pcgHash33(c);
  float t = shaderTime * (2.0 * PI / 3600.0);
  float a = sin(floor(mix(500.0, 1300.0, h.x)) * t + 6.28 * h.y);
  float b = sin(floor(mix(1500.0, 2900.0, h.y)) * t + 6.28 * h.z);
  return 1.0 + mix(0.08, 0.35, h.z * h.z) * (0.65 * a + 0.35 * b);
}

void main() {
  VS_BEGIN
  vec3 twinkledColor = vertex_normal * twinkle(vertex_normal);
  vertNormal = twinkledColor;
  normal = twinkledColor;
  vec4 v = vec4(farPlane * vertPos, 0.0);
  pos = v.xyz;
  v = mView * v;
  gl_Position = mProj * v;
  gl_Position.z = gl_Position.w;
  // VS_END
}
