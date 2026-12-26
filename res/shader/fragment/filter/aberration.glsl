#include filter
#include math
#include color
#include noise

#group 2
layout(std140) uniform Params {
    float strength;
    float split;  // a plain colour split on top (speed): share of the distance from the centre
};

const float k = 1.00;
// Step between adjacent taps in the 7-tap kernel (spans [-7.5 * 0.0002, +7.5 * 0.0002])
const float stepScale = 0.0005;

// Precomputed normalized weights for offsets {-3, -2, -1, 0, +1, +2, +3} * stepScale,
// matching the spectral weighting pow(vec3(1.5, 1.0, 0.5), offset / (4 * 0.0002))
// of the original 18-tap kernel without per-tap pow() calls.
const vec3 W_M3 = vec3(0.056106, 0.135135, 0.355079);
const vec3 W_M2 = vec3(0.072288, 0.135135, 0.230240);
const vec3 W_M1 = vec3(0.093137, 0.135135, 0.149292);
const vec3 W_0  = vec3(0.168001, 0.189190, 0.135527);
const vec3 W_P1 = vec3(0.154610, 0.135135, 0.062770);
const vec3 W_P2 = vec3(0.199202, 0.135135, 0.040701);
const vec3 W_P3 = vec3(0.256656, 0.135135, 0.026391);

void main() {
  vec3 cc = texture(src, uv).xyz;
  vec3 c = cc;

  if (strength > 0.0) {
    vec2 dir = (uv - 0.5) * k;
    dir = sign(dir) * pow2(dir);
    float dirLen = length(dir);
    vec2 stepDir = dirLen > 0.0 ? stepScale * dir / dirLen : vec2(0.0);

    c = W_0 * cc
      + W_M3 * texture(src, uv - 3.0 * stepDir).xyz
      + W_M2 * texture(src, uv - 2.0 * stepDir).xyz
      + W_M1 * texture(src, uv - stepDir).xyz
      + W_P1 * texture(src, uv + stepDir).xyz
      + W_P2 * texture(src, uv + 2.0 * stepDir).xyz
      + W_P3 * texture(src, uv + 3.0 * stepDir).xyz;

    c *= lum(cc) / max(lum(c), 1e-8);
    c = mix(cc, c, strength);
  }

  // Red pushed outwards and blue inwards, more towards the edges
  if (split > 0.0) {
    vec2 off = (uv - 0.5) * split;
    c.r = texture(src, uv + off).r;
    c.b = texture(src, uv - off).b;
  }
  outColor = vec4(c, 1.0);
}
