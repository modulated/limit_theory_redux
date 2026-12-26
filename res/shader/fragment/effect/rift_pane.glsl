#include fragment
#include gamma
#include draw_block
#include scene_depth
#include rift

// The Shattered Pane (Hairline Rifts): space cracked like glass. Each splinter
// shows a slightly wrong piece of the sky behind it, and the cracks run out
// into nothing. As the rift wakes the splinters tilt further out of line and
// light comes along the cracks from the middle.
//
// A ball of space is split again and again by planes that pass near its
// middle. What is drawn is the cut through it that faces the camera, so it
// looks whole from every side, and its splinters slide and catch the light as
// one flies round it.

const int SPLITS = 12;
const int CRYSTALS = 18;

void main() {
  vec3 rd = normalize(pos - eye);
  mat3 F = riftFrame();
  vec3 ro = -(origin - eye) * F / size;
  vec3 d = rd * F;
  vec3 sun = normalize(starDir) * F;
  float far = readSceneDepthWorld() / size;
  float mid = -dot(ro, d);
  vec3 close_ = ro + d * max(mid, 0.0);
  float reach = length(close_);
  if (reach > RIFT_BOUND) discard;

  float beat = riftBeat();
  float wake = restless * (0.75 + 0.25 * beat);
  vec3 col = vec3(0.0);
  float a = 0.0;
  // The cut: a plane through its middle, square to the way there
  vec3 there = -ro / max(length(ro), 1e-4);
  float cut = length(ro) / max(dot(d, there), 0.05);
  if (mid > 0.0 && cut < far) {
    vec3 p = (ro + d * cut) * vec3(1.25, 0.82, 1.25);  // longer along its axis
    float r = length(p);
    vec3 cell = vec3(0.0), wall = vec3(0.0, 1.0, 0.0);
    float edge = 9.0, span = 1.35, id = seed * 0.137 + 3.7;
    for (int i = 0; i < SPLITS; i++) {
      vec3 h = hash33(vec3(id, id * 0.7 + 1.0, float(i)));
      vec3 n = normalize(h - 0.5);
      float k = hash11(id * 1.7 + 5.0) - 0.5;
      // The first few cut right across; the rest only their own splinter
      float d1 = i < 4 ? dot(p, n) - k * 0.14 : dot(p - cell, n) - k * span * 0.35;
      float flat_ = max(length(n - dot(n, there) * there), 0.15);
      if (abs(d1) / flat_ < edge) {
        edge = abs(d1) / flat_;
        wall = n * sign(d1);
      }
      cell += n * sign(d1) * span * 0.30;
      span *= 0.82;
      id = hash13(vec3(id, sign(d1) * 4.7, float(i))) * 97.0;
      if (i > 6 && length(cell) > 0.5 + 0.6 * h.x) break;
    }
    vec3 h = hash33(vec3(id, id * 0.7, 2.0));
    float ends = 0.75 + 1.0 * h.x;  // some splinters reach further than others
    float fall = smoothstep(ends, 0.30, r);
    float px = 0.75 * cut * length(fwidth(d)) + 0.0006;
    float thin = min(1.0, 0.004 / px + 0.3);

    // Each splinter leans its own way, slowly
    vec3 lean = (h - 0.5) * 2.0;
    lean += 0.25 * sin(time * 0.23 + h.zxy * 20.0);
    float tilt = 0.13 + 0.26 * wake;
    vec3 seen = riftSky(normalize(rd + F * lean * tilt));
    // Its face: mirrors a little of the sky, and flashes where it meets the star
    vec3 face = normalize(-d + lean * 0.55);
    float glint = pow(max(dot(reflect(d, face), sun), 0.0), 10.0);
    float across = clamp(0.5 + dot(p - cell, wall) * 1.6, 0.0, 1.0);
    float envMaxLod = log2(max(float(textureSize(envMap, 0).x), 1.0));
    vec3 sheen = linear(textureLod(envMap, F * reflect(d, face), max(envMaxLod - 8.0, 0.0)).xyz) * 0.6
               + starColor * (0.22 * glint + 0.030 * h.y * h.y) * (0.4 + 0.6 * across);
    col = seen * mix(1.0, 0.4 + 1.5 * h.z, fall) + sheen * fall;

    float reachOut = fall * (0.35 + 0.65 * h.y) * thin;
    float sunny = 0.25 + 0.75 * smoothstep(0.0, 0.9, dot(sun, wall));
    float crack = exp(-edge * edge / (px * px * 0.6));
    col *= 1.0 - 0.7 * exp(-edge / (px * 3.0 + 0.006)) * reachOut;
    col += vec3(0.60, 0.66, 0.85) * crack * sunny * 0.95 * reachOut;
    col += RIFT_VIOLET * (crack * 1.3 * thin + 0.30 * exp(-edge * 60.0) * wake) * (0.10 + 1.9 * wake) * exp(-r * 2.8);
    a = smoothstep(0.0, 0.35, fall);

    // The place where it broke: whole splinters gone, and the dark behind
    float core = length(cell);
    float hole = 0.13 + 0.25 * wake + 0.10 * (h.z - 0.5);
    // (a splinter goes and comes back by degrees as the hole breathes)
    float gone = smoothstep(hole + 0.05, hole - 0.05, core) * smoothstep(hole * 2.7, hole * 2.1, r);
    if (gone > 0.0) {
      float deep = fbm(p * 5.0 + d * 3.0 + vec3(0.0, time * 0.05, seed));
      vec3 under = vec3(0.004, 0.002, 0.010) + vec3(0.30, 0.15, 0.62) * deep * deep * deep * (0.4 + 3.2 * wake)
                 + vec3(1.0, 0.74, 0.92) * exp(-r * r * 38.0) * 1.4 * wake * wake;
      col = mix(col, under + vec3(0.55, 0.55, 0.80) * crack * 0.10, gone);
      a = max(a, gone);
    }
    col += RIFT_VIOLET * exp(-r * 3.0) * 0.05 * wake;
  }

  float near = far;
  if (near > mid - RIFT_BOUND) {
    int count = int(ceil(float(CRYSTALS) * crust));
    for (int i = 0; i < count; i++) {
      vec3 h = hash33(vec3(float(i), seed, 21.0)), k = hash33(vec3(float(i), seed, 27.0));
      vec3 dir = normalize(h - 0.5);
      vec3 n;
      float l = (0.05 + 0.15 * k.y * k.y) * riftLeft(i, CRYSTALS);
      float t = riftCrystal(ro, d, dir * (0.24 + 0.95 * k.x), normalize(dir + 0.7 * (k - 0.5)), l, l * (0.16 + 0.12 * k.z), n);
      if (t > 0.0 && t < near) {
        near = t;
        col = riftCrystalColor(ro + d * t, n, d, sun, RIFT_VIOLET * (0.06 + 0.5 * wake));
        a = 1.0;
      }
    }
  }

  outColor = riftOut(col, a, cut > far ? 9.0 : reach);
  if (outColor.a < 0.002) discard;
}
