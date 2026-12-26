#include fragment

/* A station's view (`UI/StationScene.lua`) down to its colours: every pixel
   of the few it is drawn into takes in a wide patch of the view. */

#group 3
uniform sampler2D src;

void main() {
  vec3 sum = vec3(0.0);
  float weight = 0.0;
  for (int i = -6; i <= 6; i++) {
    for (int j = -6; j <= 6; j++) {
      vec2 o = vec2(float(i), float(j));
      float w = exp(-dot(o, o) * 0.055);
      sum += w * textureLod(src, clamp(uv + o * vec2(0.032, 0.055), 0.01, 0.99), 0.0).xyz;
      weight += w;
    }
  }
  outColor = vec4(sum / weight, 1.0);
}
