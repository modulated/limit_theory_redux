/* -- Instanced World-View-Projection via texture-fetch (asteroids) ----------
   Texture-fetch instancing variant (GL 3.3): per-instance attribute is a
   u32 INDEX (location 10) into a static data texture. The texture holds
   4 RGBA32F texels per asteroid, laid out as W x H (W = 4096, multiple of
   4 so an asteroid's texels never straddle a row):
     texel i*4+0: rotScale column 0
     texel i*4+1: rotScale column 1
     texel i*4+2: rotScale column 2
     texel i*4+3: xyz = world position (belt-relative), w = scale
   and in the rotScale texels' spare w: spin (rad/s), phase (0..2pi) and
   drift amplitude (game units), for a slow tumble and a back-and-forth
   drift. AsteroidBeltRenderer.motionAt does the same sums for the rocks
   made real near the ship, so a rock does not jump when it changes over.
   The eye-relative translation (beltOrigin + pos - eye) is composed here,
   so the producer uploads 4 bytes/instance instead of an 84-byte
   InstanceData - the key to 100k+ asteroids on the main thread.
   Maps 1:1 to a storage buffer under wgpu.
----------------------------------------------------------------------------- */

#include vertex


// Group 2: the per-draw block (`pass:alloc`) and the instance data texture.
#group 2
layout(std140) uniform InstanceParams {
  vec3 originRelEye;
  float time;  // seconds, for the tumble and drift
};
uniform sampler2D instanceDataTex;

layout(location = 10) in uint instanceIndex;

out vec3 objPos;
out float vertScale;

/* `v` turned by `angle` about the unit `axis` (Rodrigues). */
vec3 rotateAbout(vec3 v, vec3 axis, float angle) {
  float c = cos(angle), s = sin(angle);
  return v * c + cross(axis, v) * s + axis * dot(axis, v) * (1.0 - c);
}

void main() {
  VS_BEGIN
  int t = int(instanceIndex) * 4;
  int W = textureSize(instanceDataTex, 0).x;
  ivec2 base = ivec2(t % W, t / W);
  vec4 c0 = texelFetch(instanceDataTex, base, 0);
  vec4 c1 = texelFetch(instanceDataTex, base + ivec2(1, 0), 0);
  vec4 c2 = texelFetch(instanceDataTex, base + ivec2(2, 0), 0);
  mat3 rs = mat3(c0.xyz, c1.xyz, c2.xyz);
  vec4 posScale = texelFetch(instanceDataTex, base + ivec2(3, 0), 0);

  /* Tumble about an axis of its own, and drift to and fro along it */
  float spin = c0.w, phase = c1.w, drift = c2.w;
  vec3 axis = normalize(vec3(sin(phase * 1.7 + 0.3), cos(phase * 2.3), sin(phase * 3.1 + 1.1)));
  float angle = spin * time;
  vec3 vp = rotateAbout(vertex_position, axis, angle);
  float driftRate = 0.1 + 0.2 * phase / 6.2831853;
  vec3 offset = axis * drift * sin(time * driftRate + phase);

  normal = normalize(rs * rotateAbout(vertex_normal, axis, angle));
  /* The producer subtracts (beltOrigin - cameraEye) on the CPU in double
     precision and passes the small-magnitude result as originRelEye; the
     baked posScale.xyz is belt-relative. Composing in float32 here avoids
     the catastrophic cancellation (ULP ~1 GU at AU-scale coords) that
     jittered asteroids when origin and eye were both ~1e7. */
  vec3 wp = rs * vp + (posScale.xyz + offset + originRelEye);
  pos = wp;
  objPos = vertex_position;
  vertScale = posScale.w;
  gl_Position = mProj * (mView * vec4(wp, 1.0));
  VS_END
}
