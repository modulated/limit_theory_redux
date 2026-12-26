/* A thing in the sky: a quad on the far plane (include/sky_object.glsl). */

#include vertex
#include sky_object

void main() {
  VS_BEGIN
  vec3 across = cross(skyDir.xyz, skyAlong.xyz);
  vertPos = skyDir.xyz + skyAlong.xyz * (vertex_uv.x * skyAlong.w) + across * (vertex_uv.y * skyColor.w);
  normal = vertNormal;
  vec4 v = vec4(farPlane * vertPos, 0.0);
  pos = v.xyz;
  v = mView * v;
  gl_Position = mProj * v;
  gl_Position.z = gl_Position.w;
}
