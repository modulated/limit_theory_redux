#include fragment
#include math
#include color

#group 2
layout(std140) uniform Params {
    vec2 size;
};
#group 3
uniform sampler2D src;

vec3 safeSample(vec2 p) {
  vec3 s = texture(src, p).xyz;
  // Strip NaN/Inf and cap extreme HDR values so one bad pixel cannot poison the
  // separable blur passes into screen-height vertical/horizontal dropout bands.
  if (isnan(s.x) || isinf(s.x)) s.x = 0.0;
  if (isnan(s.y) || isinf(s.y)) s.y = 0.0;
  if (isnan(s.z) || isinf(s.z)) s.z = 0.0;
  return clamp(s, vec3(0.0), vec3(64.0));
}

void main() {
  vec2 d = 1.0 / size;
  vec3 c = 0.25 * (safeSample(uv + vec2(-d.x, -d.y)) +
                   safeSample(uv + vec2( d.x, -d.y)) +
                   safeSample(uv + vec2(-d.x,  d.y)) +
                   safeSample(uv + vec2( d.x,  d.y)));
  float a = lum(c);
  // c *= (1.0 - exp(-lum(c))) / lum(c);
  outColor = vec4(c, a);
}
