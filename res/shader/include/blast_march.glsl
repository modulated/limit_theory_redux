// Draws the blast its includer described (see blast.glsl):
//   const float BOUND            the radius of what `volume` fills, in sizes
//   float hole()                 the radius of a black ball at its centre (0: none)
//   void volume(p, em, ext)      light given off and light lost at a point
//   vec3 sheen(ro, rd, tm)       what is worked out along the ray: sparks, rings
//   vec4 glare()                 the flash's colour and strength, lighting the soot
// Written for premultiplied blending: soot and the black ball darken what is behind.
const int MAX_STEPS = 64;

vec3 inFrame(vec3 v) { return vec3(dot(v, BOW), dot(v, TOP), dot(v, cross(BOW, TOP))); }

void main() {
  vec3 rdw = normalize(pos - eye);
  gPixel = max(length(fwidth(rdw)), 1e-5);
  vec3 ro = inFrame(eye - CENTRE) / SIZE, rd = inFrame(rdw);
  float mid = -dot(ro, rd);
  float miss = length(ro + rd * mid);
  float inside = step(length(ro), REACH);
  if (miss > REACH || (mid < 0.0 && inside < 0.5)) discard;
  float tm = min(readSceneDepthWorld() / SIZE, 1e6);

  // The black ball is a surface: nothing behind it is seen
  float dark = 0.0, R = hole();
  if (R > 0.0 && miss < R) {
    float t = mid - sqrt(R * R - miss * miss);
    if (t > 0.0 && t < tm) {
      tm = t;
      // (its edge a pixel soft)
      dark = clamp((R - miss) / max(gPixel * mid, 1e-5), 0.0, 1.0);
    }
  }

  vec3 light = vec3(0.0);
  float through = 1.0;
  if (miss < BOUND) {
    float h = sqrt(BOUND * BOUND - miss * miss);
    float from = max(mid - h, 0.0), to = min(mid + h, tm);
    int steps = clamp(int(STEPS + 0.5), 10, MAX_STEPS);
    float ds = 2.0 * h / float(steps);
    float s = from + ds * fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    vec4 flash = glare();
    for (int i = 0; i < MAX_STEPS; i++) {
      if (i >= steps || s > to || through < 0.02) break;
      vec3 p = ro + rd * s, em = vec3(0.0);
      float ext = 0.0;
      volume(p, em, ext);
      float edge = 1.0 - smoothstep(BOUND * 0.80, BOUND * 0.99, length(p));
      em *= edge;
      ext *= edge;
      if (ext + em.x + em.y + em.z > 0.0) {
        em += ext * vec3(0.034, 0.031, 0.030) * (vec3(0.8, 0.78, 0.75) + flash.rgb * flash.a * 0.7 / (0.3 + dot(p, p)));
        light += through * em * ds;
        through *= exp(-ext * ds);
      }
      s += ds;
    }
  }
  light += sheen(ro, rd, tm) * mix(0.45, 1.0, through) * (1.0 - smoothstep(REACH * 0.8, REACH, miss));

  // Exposed for the scene, whose bloom and tone curve do the rest; the
  // brightest stay above the bloom's threshold without burning out
  const float EXPOSURE = 0.34, PEAK = 3.4;
  light = max(light * EXPOSURE, vec3(0.0));
  light *= 1.0 / (1.0 + max(max(light.r, light.g), light.b) / PEAK);
  outColor = vec4(light, 1.0 - through * (1.0 - dark));
}
