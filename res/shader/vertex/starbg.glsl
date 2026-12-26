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

// Varyings: the half-width of the star's quad, in radians
flat out float starHalf;

// Whole turns an hour, where shaderTime wraps
float turns(float perHour, float phase) {
  return sin(floor(perHour) * shaderTime * (2.0 * PI / 3600.0) + 6.28318 * phase);
}

// A star's own light over time, about 1. Each has its rates and moments from
// its colour, which no two stars share. They flicker in spells: still for some
// seconds, then alive for a few. The bright ones more, a little in colour too
vec3 twinkle(vec3 c) {
  vec3 h = pcgHash33(c);
  vec3 k = pcgHash33(c.zxy + 3.0);
  float bright = smoothstep(0.05, 0.8, max3(c.x, c.y, c.z));
  float spell = smoothstep(-0.5, 0.9, turns(mix(180.0, 420.0, h.x), h.y));
  float a = turns(mix(3200.0, 6400.0, h.y), h.z);
  float b = turns(mix(7000.0, 12500.0, h.z), k.x);
  float deep = mix(0.42, 0.72, bright) * mix(0.45, 1.0, k.y) * mix(0.30, 1.0, spell);
  vec3 f = vec3(1.0 + deep * (0.6 * a + 0.4 * b));
  f += 0.30 * deep * bright * vec3(b, 0.0, -b);

  // One in a hundred or so is a variable star
  if (k.z < 0.008) {
    // Swells quickly and fades slowly, over half a minute to two
    float s = fract(floor(mix(30.0, 110.0, h.x)) * shaderTime / 3600.0 + h.y);
    f *= mix(0.35, 1.7, smoothstep(0.0, 0.18, s) * (1.0 - smoothstep(0.18, 1.0, s)));
  } else if (k.z < 0.014) {
    // Something passes in front of it, for a few seconds each time
    float s = fract(floor(mix(40.0, 90.0, h.x)) * shaderTime / 3600.0 + h.y);
    f *= 1.0 - 0.75 * smoothstep(0.0, 0.02, s) * (1.0 - smoothstep(0.08, 0.10, s));
  }
  return max(f, vec3(0.0));
}

void main() {
  VS_BEGIN
  vec3 light = vertex_normal * twinkle(vertex_normal);
  vertNormal = light;
  normal = light;
  starHalf = length(vertex_uv);
  vec4 v = vec4(farPlane * vertPos, 0.0);
  pos = v.xyz;
  v = mView * v;
  gl_Position = mProj * v;
  gl_Position.z = gl_Position.w;
  // VS_END
}
