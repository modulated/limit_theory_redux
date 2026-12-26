#include fragment
#include deferred
#include gamma
#include color
#include fog

const float kShimmer = 0.16;  // how much the brightest filaments swell and fade
const float kDrift = 0.022;   // how far the gas wanders from its place, in radians

// Whole turns an hour, where shaderTime wraps
float turns(float perHour) {
  return perHour * shaderTime * (2.0 * 3.14159265 / 3600.0);
}

// Slow light travelling through the gas, -1..1: three waves bent by each other
float shimmer(vec3 p) {
  vec3 q = p * 7.0;
  q += 0.9 * sin(q.yzx * 1.3 + vec3(turns(31.0), turns(-23.0), turns(37.0)));
  q += 0.6 * sin(q.zxy * 2.1 + vec3(turns(-53.0), turns(47.0), turns(41.0)));
  return sin(q.x + turns(97.0)) * sin(q.y - turns(71.0)) * 0.6 + 0.4 * sin(q.z * 1.7 + turns(113.0));
}

// The gas drifting: it gathers here and thins there, over many minutes. Too
// slow to see move; look again later and it has changed
vec3 drift(vec3 V) {
  vec3 q = V.yzx * 3.1 + vec3(turns(2.0), turns(-3.0), turns(1.0));
  vec3 w = sin(q + 1.3 * sin(V.zxy * 4.3 + vec3(turns(-1.0), turns(3.0), turns(2.0))));
  w += 0.45 * sin(V.zxy * 8.7 + 2.0 * w.yzx + vec3(turns(5.0), turns(4.0), turns(-7.0)));
  return normalize(V + kDrift * (w - V * dot(V, w)));
}

void main() {
  vec3 V = normalize(vertPos);
  vec3 at = drift(V);
  vec3 c = texture(envMap, at).xyz;

  // Only the filaments shimmer: what stands out from the gas about it
  float l = lum(c);
  float envMaxLod = log2(max(float(textureSize(envMap, 0).x), 1.0));
  float around = lum(textureLod(envMap, at, max(envMaxLod - 6.0, 0.0)).xyz);
  float filament = smoothstep(0.0, 0.12, l - 0.8 * around);
  c *= 1.0 + kShimmer * filament * shimmer(V);

  gl_FragDepth = 1.0;

  setAlbedo(linear(c.xyz));
  setAlpha(1.0);
  setDepth();
  setNormal(-normalize(vertPos));
  setRoughness(0);
  setMaterial(Material_NoShade);
}
