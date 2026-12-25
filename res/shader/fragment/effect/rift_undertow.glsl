#include fragment
#include gamma
#include draw_block
#include scene_depth
#include rift

// The Undertow (Open Rifts): a black pit with dust and broken crystal winding
// down into it from both sides. As the rift wakes the pit widens, the dust
// turns faster and glows at the lip before it goes under.
//
// Edge-on the dust would hide the pit, so the whole of it leans towards
// whoever looks: turning smoothly as one flies round it, it never shows less
// of its face than LEAN allows.

const int STEPS = 32;
const float LEAN = 1.02;    // the most it tips away from the eye, radians
const int CRYSTALS = 26;
const float RIM = 1.95;     // how far out the dust reaches
const float THICK = 0.42;   // and how far above and below, at most

// The frame turned so its axis stands LEAN * sin(angle) from `to`, where it
// stood at that angle
mat3 leaning(mat3 f, vec3 to) {
  vec3 k = cross(to, f[1]);
  float s = length(k);
  if (s < 1e-4) return f;
  k /= s;
  float turn = LEAN * s - atan(s, dot(to, f[1]));
  float c = cos(turn), n = sin(turn);
  mat3 r;
  for (int i = 0; i < 3; i++)
    r[i] = f[i] * c + cross(k, f[i]) * n + k * dot(k, f[i]) * (1.0 - c);
  return r;
}

void main() {
  vec3 rd = normalize(pos - eye);
  mat3 F = leaning(riftFrame(), normalize(eye - origin));
  vec3 ro = -(origin - eye) * F / size;
  vec3 d = rd * F;
  vec3 sun = normalize(starDir) * F;
  float far = readSceneDepthWorld() / size;
  float mid = -dot(ro, d);
  vec3 close_ = ro + d * max(mid, 0.0);
  float reach = length(close_);
  if (reach > RIFT_BOUND) discard;

  float beat = riftBeat();
  float pit = (0.17 + 0.13 * restless + 0.015 * restless * beat) * (0.4 + 0.6 * strength);
  vec3 col = vec3(0.0);
  float a = 0.0;

  // The sky bends round the pit; far enough out it is the sky again
  float inPit = -1.0;
  if (mid > 0.0 && mid < far) {
    vec3 toward = -close_ / max(reach, 1e-4);
    float bent = smoothstep(pit * 5.0, pit * 2.2, reach);
    if (reach < pit) {
      inPit = mid - sqrt(pit * pit - reach * reach);
      a = 1.0;
    } else if (bent > 0.0) {
      col = riftSky(normalize(rd + F * toward * 0.9 * pit * pit / (reach * reach) * bent)) * bent;
      col *= smoothstep(pit, pit * 1.12, reach);
      a = bent;
    }
  }

  // The dust: march only where it can be
  float t0 = 0.0, t1 = inPit > 0.0 ? inPit : far;
  float dy = abs(d.y) < 1e-4 ? 1e-4 : d.y;
  float ya = (-THICK - ro.y) / dy, yb = (THICK - ro.y) / dy;
  t0 = max(t0, min(ya, yb));
  t1 = min(t1, max(ya, yb));
  float half_ = sqrt(max(RIM * RIM - dot(ro, ro) + mid * mid, 0.0));
  t0 = max(t0, mid - half_);
  t1 = min(t1, mid + half_);
  vec3 dust = vec3(0.0);
  float through = 1.0;
  if (t1 > t0) {
    float dt = (t1 - t0) / float(STEPS);
    float t = t0 + dt * hash13(vec3(gl_FragCoord.xy, fract(time) * 61.0));
    float spin = time * 0.10 + churn * 0.22;
    for (int i = 0; i < STEPS && through > 0.02; i++, t += dt) {
      vec3 p = ro + d * t;
      float r = length(p.xz);
      if (r > RIM) continue;
      // Thin at the edge, drawn in towards the pit from above and below
      float sheet = 0.035 + 0.045 * r + 0.16 * exp(-r * 4.5);
      float ang = atan(p.z, p.x);
      float h = p.y - 0.05 * sin(ang * 2.0 + seed) * r;
      float slab = exp(-h * h / (sheet * sheet));
      if (slab < 0.02) continue;
      float turn = ang + 2.6 * log(r + 0.1) + spin;
      vec2 c = vec2(cos(turn), sin(turn));
      float broad = fbm(vec3(c * 1.9, r * 2.6 + h * 2.0 + seed));
      float fine = vnoise(vec3(c * 4.5, r * 11.0 + h * 9.0 + seed));
      float dens = clamp((broad * 0.62 + fine * 0.46 - 0.50) * 6.0, 0.0, 1.0) * slab
                 * smoothstep(RIM, 0.75, r + 0.5 * (broad - 0.5)) * smoothstep(pit * 0.9, pit * 1.5, r);
      if (dens < 0.004) continue;
      float lit = 0.35 + 0.65 * clamp(0.5 + 0.5 * dot(p / max(length(p), 1e-3), sun) + 0.8 * h / sheet * sun.y, 0.0, 1.0);
      vec3 e = mix(vec3(0.022, 0.020, 0.026), vec3(0.44, 0.36, 0.31), smoothstep(0.3, 0.75, fine)) * (starColor * lit + 0.12);
      float lip = max(length(p) - pit, 0.0);
      e += vec3(1.0, 0.55, 0.32) * exp(-lip * 7.5) * (0.30 + 3.0 * restless * (0.6 + 0.4 * beat)) * (0.15 + 1.6 * fine * fine);
      e += RIFT_VIOLET * exp(-lip * 16.0) * (0.25 + 1.4 * restless);
      float al = 1.0 - exp(-dens * dt * 17.0);
      dust += through * al * e;
      through *= 1.0 - al;
    }
  }
  col = col * through + dust;
  a = 1.0 - (1.0 - a) * through;

  float near = inPit > 0.0 ? min(inPit, far) : far;
  if (near > mid - RIFT_BOUND) {
    int count = int(ceil(float(CRYSTALS) * crust));
    float drift = time * 0.02 + churn * 0.05;
    for (int i = 0; i < count; i++) {
      vec3 h = hash33(vec3(float(i), seed, 21.0)), k = hash33(vec3(float(i), seed, 27.0));
      float r = 0.50 + 1.25 * h.y, an = h.x * 6.2831853 - drift / r;
      vec3 c = vec3(cos(an) * r, 0.16 * (h.z - 0.5), sin(an) * r);
      vec3 n;
      float l = (0.035 + 0.13 * k.y * k.y * k.y) * riftLeft(i, CRYSTALS);
      float t = riftCrystal(ro, d, c, normalize(k - 0.5), l, l * (0.18 + 0.16 * k.x), n);
      if (t > 0.0 && t < near) {
        near = t;
        vec3 stone = riftCrystalColor(ro + d * t, n, d, sun, vec3(1.0, 0.6, 0.45) * (0.05 + 0.35 * restless));
        float sunk = t > mid ? mix(1.0, through, 0.7) : mix(1.0, through, 0.25);  // half lost in the dust
        col = stone * sunk + dust * (1.0 - sunk);
        a = 1.0;
      }
    }
  }

  outColor = riftOut(col, a, mid > far ? 9.0 : reach);
  if (outColor.a < 0.002) discard;
}
