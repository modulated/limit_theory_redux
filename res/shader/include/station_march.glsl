#ifndef include_station_march
#define include_station_march

/* Looks along each pixel's ray into a station's view (`station_scene`):
   steps to the first solid, gathers the lamps' glow on the way, and grades
   what it finds. The last thing a scene includes. */

const int MARCH_STEPS = 150;

vec3 facing(vec3 p, float t) {
  vec2 e = vec2(max(0.002, t * 0.0012), 0.0);
  float d = solids(p).x;
  return normalize(vec3(solids(p + e.xyy).x, solids(p + e.yxy).x, solids(p + e.yyx).x) - d);
}

void main() {
  vec3 from;
  vec3 to;
  float zoom;
  stage(from, to, zoom);

  vec2 at = (2.0 * uv - 1.0) * vec2(view.x / view.y, 1.0);
  vec3 ahead = normalize(to - from);
  vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), ahead));
  vec3 up = cross(ahead, right);
  vec3 rd = normalize(at.x * right + at.y * up + zoom * ahead);

  /* The size of a pixel at one metre: nothing finer is worth a step */
  float fine = 0.7 / (view.y * zoom);
  float t = 0.05 + 0.1 * hash2(uv * view.xy);
  vec3 gleam = vec3(0.0);
  float kind = -1.0;
  for (int i = 0; i < MARCH_STEPS; i++) {
    vec3 p = from + rd * t;
    vec2 d = solids(p);
    if (d.x < fine * t + 0.0004) {
      kind = d.y;
      break;
    }
    float go = d.x * STEP;
    vec4 g = glow(p);
    go = min(go, max(0.05 + 0.004 * t, abs(g.w) * 0.7 + 0.02));
    gleam += g.rgb * go * GLOW / (GLOW + g.w * g.w) * exp(-t * HAZE);
    t += go;
    if (t > REACH) break;
  }

  vec3 c;
  if (kind >= 0.0) {
    vec3 p = from + rd * t;
    c = mix(haze(rd, p), surface(p, facing(p, t), rd, kind), exp(-t * HAZE));
  } else {
    c = mix(haze(rd, from + rd * REACH), sky(rd), exp(-REACH * HAZE * SKY_HAZE));
  }
  c = (c + gleam) * EXPOSURE;
  c = (c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14);
  c = pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2));
  c *= mix(0.62, 1.0, pow(16.0 * uv.x * uv.y * (1.0 - uv.x) * (1.0 - uv.y), 0.22));
  outColor = vec4(c, 1.0);
}

#endif
