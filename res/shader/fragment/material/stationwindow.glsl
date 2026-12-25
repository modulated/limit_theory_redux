#include fragment
#include deferred
#include draw_block
#include cloak

#group 1
layout(std140) uniform MaterialParams {
  vec3 color0; // warm
  vec3 color1; // dim
  vec3 color2; // cool
  vec3 color3; // accent
};

void main() {
  // Palette slot encoded in uv.y (0 = warm, 1 = dim, 2 = cool, 3 = accent).
  int slot = clamp(int(uv.y + 0.5), 0, 3);
  vec3 light = color0;
  if (slot == 1) {
    light = color1;
  } else if (slot == 2) {
    light = color2;
  } else if (slot == 3) {
    light = color3;
  }
  float materialId = Material_NoShade;
  applyCloak(light, normal, materialId);
  setAlbedo(light);
  setAlpha(1.0);
  setMaterial(materialId);
  setDepth();
  FRAGMENT_CORRECT_DEPTH;
}
