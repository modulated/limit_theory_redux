/* The lights of a station. `uv.y` is twice the palette slot plus the place up the
   pane, `uv.x` twice the cell plus the place across it; a cell is sixteen times
   the kind of light, plus a number that sets it apart from its neighbours
   (MeshBuilder's `lampKind`). */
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

float hash1(float n) { return fract(sin(n * 91.345) * 47453.5453); }

void main() {
  int slot = clamp(int(floor(uv.y * 0.5)), 0, 3);
  vec3 tint = slot == 0 ? color0 : slot == 1 ? color1 : slot == 2 ? color2 : color3;
  float cell = floor(uv.x * 0.5);
  vec2 q = clamp(vec2(uv.x - cell * 2.0, uv.y - float(slot) * 2.0), 0.0, 1.0);
  int kind = int(floor(cell / 16.0));   // 0 window, 1 lamp, 2 curtain
  float seed = cell + float(slot) * 7.0;
  vec2 w = max(fwidth(q), vec2(1e-5));
  // What is finer than a pixel or two is shown as its average
  float near = 1.0 - smoothstep(0.25, 0.8, max(w.x, w.y));
  vec2 d = min(q, 1.0 - q);
  vec3 light;
  if (kind == 2) {
    // A curtain of light: bright where it is held, thin in the middle
    float edge = exp(-d.y * 9.0) + 0.6 * exp(-d.x * 14.0);
    float ripple = 0.85 + 0.15 * sin(q.y * 46.0 - shaderTime * 1.7 + sin(q.x * 9.0));
    light = tint * (0.42 + 1.1 * edge) * ripple;
  } else if (kind == 1) {
    float body = smoothstep(0.0, 0.42, d.x) * smoothstep(0.0, 0.42, d.y);
    float hot = body * body;
    vec3 deep = tint * tint * 0.55;
    vec3 lit = mix(deep, tint * 1.05, body) + (tint * 0.5 + 0.5) * hot * 1.25;
    light = mix(tint * 0.95, lit, near);
  } else {
    // A room behind the glass: the eye's ray into a box one pane deep
    vec3 dpx = dFdx(pos), dpy = dFdy(pos);
    vec2 dqx = dFdx(q), dqy = dFdy(q);
    float det = dqx.x * dqy.y - dqx.y * dqy.x;
    vec3 T = (dpx * dqy.y - dpy * dqx.y) / (abs(det) < 1e-12 ? 1e-12 : det);
    vec3 B = (dpy * dqx.x - dpx * dqy.x) / (abs(det) < 1e-12 ? 1e-12 : det);
    vec3 N = normalize(normal), V = normalize(pos);
    vec3 ray = vec3(dot(V, T) / dot(T, T), dot(V, B) / dot(B, B), max(-dot(V, N), 0.05) / length(B));
    vec3 inv = 1.0 / (abs(ray) + 1e-4);
    vec3 at = vec3((ray.x > 0.0 ? 1.0 - q.x : q.x) * inv.x, (ray.y > 0.0 ? 1.0 - q.y : q.y) * inv.y, 1.4 * inv.z);
    float t = min(at.x, min(at.y, at.z));
    vec3 h = vec3(q, 0.0) + ray * t;
    float depth = h.z / 1.4;
    float room = 0.35 + 0.9 * hash1(seed);
    float ceil_ = smoothstep(0.55, 1.0, h.y);
    vec3 wall = tint * (0.10 + 0.50 * h.y * h.y) * (1.0 - 0.45 * depth);
    float strip = (t == at.y && ray.y > 0.0) ? smoothstep(0.30, 0.10, abs(h.x - 0.5)) : 0.0;
    wall += (tint * 0.6 + 0.4) * (strip * 1.7 + 0.25 * ceil_);
    // Something stands in some of them
    float px = 0.2 + 0.6 * hash1(seed + 3.0);
    float block = step(0.5, hash1(seed + 5.0)) * step(abs(h.x - px), 0.10) * step(h.y, 0.55) * step(0.3, depth);
    wall *= 1.0 - 0.75 * block;
    float frame = smoothstep(0.03, 0.09, min(d.x * 1.6, d.y));
    float fres = pow(1.0 - max(-dot(V, N), 0.0), 4.0);
    vec3 glass = wall * 1.9 * room * frame + vec3(0.10, 0.13, 0.17) * fres;
    light = mix(tint * 0.75 * room, glass, near);
  }
  float materialId = Material_NoShade;
  applyCloak(light, normal, materialId);
  setAlbedo(light);
  setAlpha(1.0);
  setMaterial(materialId);
  setDepth();
  FRAGMENT_CORRECT_DEPTH;
}
