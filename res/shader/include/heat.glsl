// The light of hot steel: nothing when cold, red, then orange, then near white
vec3 heatGlow(float t) {
  t = clamp(t, 0.0, 1.0);
  float t2 = t * t;
  return vec3(1.25 * smoothstep(0.02, 0.85, t), 0.50 * t2 * t, 0.12 * t2 * t2 * t);
}
