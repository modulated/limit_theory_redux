#include fragment
#include loading_noise

/* The faint clouds behind the loading screens (`UI/LoadingBodies.lua`),
   drawn once into a small texture. */

#group 2
layout(std140) uniform Params {
  float skyAspect;
};

void main() {
  vec2 p = vec2(uv.x * skyAspect, uv.y);
  float gas = turnedFbm(vec3(p * 1.7, 1.0) + turnedFbm(vec3(p * 2.6, 4.0), 5) * 1.3, 7);
  float gap = turnedFbm(vec3(p * 1.1 + 7.0, 2.0), 4);
  float warm = turnedFbm(vec3(p * 1.3, 9.0), 4);
  float cloud = smoothstep(0.46, 0.82, gas) * smoothstep(0.35, 0.7, gap);
  vec3 c = vec3(0.0016, 0.0026, 0.0055);
  c += mix(vec3(0.010, 0.026, 0.046), vec3(0.045, 0.026, 0.026), smoothstep(0.4, 0.65, warm)) * cloud * 1.1;
  outColor = vec4(pow(c, vec3(1.0 / 1.9)), 1.0);
}
