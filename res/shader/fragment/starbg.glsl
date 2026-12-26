#include fragment
#include deferred
#include gamma
#include color
#include math

flat in float starHalf;

// Group 2: set with `pass:alloc` before drawing the stars.
#group 2
layout(std140) uniform StarBackgroundParams {
  float brightnessScale;
};

// A star: a round point, never narrower than the pixels it falls on (dimmed
// for what that adds, so a star keeps its light as it moves across them), and
// about a bright one a soft glow. `uv` is the place in its quad, in radians.
void main() {
  const float kPoint = 0.00055;
  float r = length(uv);
  float pixel = max(length(dFdx(uv)), length(dFdy(uv)));
  float wide = max(kPoint, 0.62 * pixel);
  float light = max3(vertNormal.x, vertNormal.y, vertNormal.z);
  float edge = 1.0 - smoothstep(0.35, 0.70, r / starHalf);
  float a = exp(-pow2(r / wide)) * min(1.0, pow2(kPoint / wide) * 1.6);
  a += 0.020 * smoothstep(0.25, 2.0, light) * exp(-r / 0.0032) * edge;
  vec3 c = vertNormal * (a * brightnessScale);
  // The heart of a bright star is white, whatever its glow
  float hot = smoothstep(1.0, 6.0, max3(c.x, c.y, c.z));
  c = mix(c, vec3(max3(c.x, c.y, c.z)), 0.5 * hot);
  if (max3(c.x, c.y, c.z) < 1e-4) {
    discard;
  }

  // Dust in front dims it
  c *= texture(envMap, vertPos).w;

  setAlbedo(c);
  setAlpha(1.0);
}
