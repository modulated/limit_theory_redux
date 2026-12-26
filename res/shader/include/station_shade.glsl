#ifndef include_station_shade
#define include_station_shade

/* How shut in a point is, for a station's view (`station_scene`): included
   once the scene has its `solids`. */

float openness(vec3 p, vec3 n) {
  float s = 0.0;
  float w = 1.0;
  for (int i = 1; i < 5; i++) {
    float h = 0.14 * float(i * i);
    s += w * max(h - solids(p + n * h).x, 0.0) / h;
    w *= 0.65;
  }
  return clamp(1.0 - s * 0.52, 0.0, 1.0);
}

#endif
