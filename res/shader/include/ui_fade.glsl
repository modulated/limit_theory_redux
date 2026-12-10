/* -- A UI background's fade (`Renderer::imm_backdrop`) --------------------------
   `imm_r` = [side, solid, fade, frost]: from the `side` edge (0 none, 1 left,
   2 right, 3 top, 4 bottom) the background is whole for `solid` of the quad,
   then fades out over the next `fade` (both fractions of the quad along that
   axis). `local` is the pixel's place in the quad, (0, 0) its top left.
----------------------------------------------------------------------------- */

float ui_fade_mask(vec2 local) {
  float side = imm_r.x;
  if (side < 0.5) {
    return 1.0;
  }
  float d = side < 1.5 ? local.x
          : side < 2.5 ? 1.0 - local.x
          : side < 3.5 ? local.y
          : 1.0 - local.y;
  float t = clamp((d - imm_r.y) / max(imm_r.z, 1e-4), 0.0, 1.0);
  /* Eased, so the far edge melts away with no visible line. */
  return 1.0 - t * t * (3.0 - 2.0 * t);
}
