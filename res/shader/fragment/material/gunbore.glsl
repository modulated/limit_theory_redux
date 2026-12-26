/* The unlit parts of a gun, by `uv.y`: 0 the inside of a barrel (`uv.x` is how
   deep, 0 at the mouth to 1 at the bottom), 1 a strip that lights as the gun
   fires, 2 a tool's lens, always lit. `drawUser[0].x` is the gun's heat, 0..1. */
#include fragment
#include deferred
#include draw_block
#include cloak
#include heat

#group 1
layout(std140) uniform MaterialParams {
  vec3 color;
};

void main() {
  float heat = clamp(drawUser[0].x, 0.0, 1.0);
  vec3 light;
  if (uv.y < 0.5) {
    light = vec3(0.012, 0.013, 0.015) * (1.0 - uv.x) + heatGlow(heat * (0.50 + 0.60 * uv.x)) * 1.2;
  } else {
    // Bright where it faces the eye, deep in colour at its edges
    float facing = clamp(-dot(normalize(normal), normalize(pos)), 0.0, 1.0);
    float core = facing * facing * facing;
    vec3 lit = color * (0.30 + 0.95 * core) + (color * 0.5 + 0.5) * core * core * 0.9;
    light = lit * (uv.y < 1.5 ? 0.05 + 0.75 * heat : 1.0);
  }
  float materialId = Material_NoShade;
  applyCloak(light, normal, materialId);
  setAlbedo(light);
  setAlpha(1.0);
  setMaterial(materialId);
  setDepth();
  FRAGMENT_CORRECT_DEPTH;
}
