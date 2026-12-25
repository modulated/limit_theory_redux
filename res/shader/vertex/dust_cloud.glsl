// Dust clouds (SpaceDustEntity, paired with effect/dust_cloud.glsl): thin
// billows in the same wrapping cube as the dust, much larger. Each is a quad
// that faces the view, all its corners at the cloud's place in the unit cube
// (vertex_position); vertex_normal.x is its size (a share of the cube), .y how
// it is turned, and uv the corner (-1..1).
#include vertex_scene
#include math

#define camFrac (drawUser[0].xyz)  // the camera's place in the cube (0..1)
#define cell (drawUser[0].w)       // cube size (game units)
#define opacity (drawUser[1].w)

out float fade;

void main() {
  VS_BEGIN
  // Camera-relative place in the cube around the camera: -cell/2 .. cell/2
  vec3 rel = (fract(vertex_position - camFrac) - 0.5) * cell;
  float size = vertex_normal.x * cell;
  float cs = cos(vertex_normal.y);
  float sn = sin(vertex_normal.y);
  vec2 corner = mat2(cs, sn, -sn, cs) * vertex_uv * size;
  vec4 p = mView * vec4(rel, 1.0);
  p.xy += corner;
  gl_Position = mProj * p;

  // Gone at the cube's faces, where it wraps, and before the camera is in it
  vec3 a = abs(rel) / (0.5 * cell);
  float faces = 1.0 - smoothstep(0.55, 0.95, max(a.x, max(a.y, a.z)));
  float near = smoothstep(0.5 * size, 1.5 * size, length(rel));
  fade = opacity * faces * near;
  uv = vertex_uv;
  pos = (mViewInv * p).xyz;
  VS_END
}
