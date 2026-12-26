/* The glow of a hot barrel, added over its metal: `uv.x` is how much of the
   gun's heat (`drawUser[0].x`) reaches that part of it. */
#include fragment
#include draw_block
#include heat

void main() {
  float t = clamp(drawUser[0].x, 0.0, 1.0) * uv.x;
  // Nothing is added to a cold gun, or a cloaked one
  if (t < 0.03 || drawUser[1].x > 0.01) discard;
  // Fainter toward its edges, so a barrel still looks round
  float facing = clamp(-dot(normalize(normal), normalize(pos)), 0.0, 1.0);
  outColor = vec4(heatGlow(t) * (0.30 + 0.70 * facing), 1.0);
  FRAGMENT_CORRECT_DEPTH;
}
