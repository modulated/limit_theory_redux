#include fragment
#include deferred
#include gamma
#include color
#include math

// Group 2: set with `pass:alloc` before drawing the stars.
#group 2
layout(std140) uniform StarBackgroundParams {
  float brightnessScale;
};

void main() {
  float r = length(uv);
  float a = 0.5 * exp(-9.0 * sqrt(r)) + exp(-pow2(30.0 * r));
  vec3 c = vertNormal * (a * a * brightnessScale);
  if (max3(c.x, c.y, c.z) < 1e-4) {
    discard;
  }

  vec4 bg = min(linear(texture(envMap, vertPos)), vec4(1.0));  // not the star's own core
  c *= mix(vec3(1.0), bg.xyz, 0.5);

  setAlbedo(c);
  setAlpha(1.0);
}
