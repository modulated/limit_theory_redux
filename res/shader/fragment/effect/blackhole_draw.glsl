#include fragment
#include math
#include draw_block
#include scene_depth

// A wormhole drawn as a black hole (the D of the title's wordmark): a black
// shadow, a thin photon ring, and a thin swirling accretion disk whose far
// side is lensed up over the top of the shadow and down under it.
//
// Each fragment's view ray is bent around the hole (the Schwarzschild photon
// orbit, integrated in steps) and the disk is drawn wherever the bent ray
// crosses its plane. A ray that falls in is black: the shadow covers what is
// behind it (alpha blend). The disk turns at the Keplerian rate (faster
// inside), so its streaks wind into spirals; the side turning towards the
// camera is brighter (Doppler beaming).
//
// Draw-block contract (the vertex stage is billboard/explosion_draw.glsl, quad
// half-extent = size * 2.45): drawUser[0] = (time, seed, strength, -),
// drawUser[1] = (origin.xyz, size), drawUser[2] = (camera up.xyz, -),
// drawUser[3] = (disk normal.xyz, -). Origin is camera-relative. Lengths in
// the shader are in horizon radii; `size` is the disk's outer radius.

#define time (drawUser[0].x)
#define seed (drawUser[0].y)
#define strength (drawUser[0].z)
#define origin (drawUser[1].xyz)
#define size (drawUser[1].w)
#define diskNormal (drawUser[3].xyz)

const float OUTER = 9.0;     // disk outer radius, horizon radii (= size)
const float INNER = 2.6;     // disk inner edge (just inside the last stable orbit)
const float BOUND = 13.5;    // the march starts and ends on this sphere
const float PHOTON = 1.5;    // the photon sphere
const int STEPS = 150;

float hash12(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

float vnoisePeriodicX(vec2 p, float period) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float ix0 = mod(i.x, period);
  float ix1 = mod(i.x + 1.0, period);
  float a = hash12(vec2(ix0, i.y));
  float b = hash12(vec2(ix1, i.y));
  float c = hash12(vec2(ix0, i.y + 1.0));
  float d = hash12(vec2(ix1, i.y + 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// The disk at a point of its plane: rgb emitted, a opacity.
vec4 disk(vec3 p, vec3 n, vec3 u, vec3 v, vec3 rd) {
  float r = length(p);
  if (r < INNER || r > OUTER) return vec4(0.0);
  float phi = atan(dot(p, v), dot(p, u));

  // Keplerian shear: inner rings lap the outer ones, winding the streaks
  float omega = 2.2 * pow(INNER / r, 1.5);
  float a = phi + omega * time;
  float ang = fract(a / TAU);
  float lr = log(r);
  float streak = 0.0;
  streak += 0.55 * vnoisePeriodicX(vec2(ang * 24.0, lr * 9.0 + seed), 24.0);
  streak += 0.30 * vnoisePeriodicX(vec2(ang * 63.0, lr * 26.0 + seed * 1.7), 63.0);
  streak += 0.15 * vnoisePeriodicX(vec2(ang * 159.0, lr * 61.0 + seed * 2.3), 159.0);
  // Fine rings, like the wordmark's wisps
  float rings = 0.78 + 0.22 * sin(lr * 30.0 + 2.0 * vnoisePeriodicX(vec2(ang * 12.0, lr * 5.0), 12.0));

  // Hot and bright at the inner edge, fading out
  float x = (r - INNER) / (OUTER - INNER);
  float heat = pow(1.0 - x, 1.3) * smoothstep(0.0, 0.05, x);
  float edge = smoothstep(1.0, 0.72, x);

  // Doppler beaming: brighter where the gas comes towards the camera
  vec3 vel = normalize(cross(n, p));
  float beta = clamp(0.55 * sqrt(INNER / r), 0.0, 0.7);
  float towards = dot(vel, -rd);
  float doppler = pow(max(0.05, 1.0 + beta * towards), 3.0);

  float bright = heat * edge * (0.35 + 0.9 * streak) * rings * doppler;
  // Ivory-white, a warmer amber towards the rim (the title's palette)
  vec3 col = mix(vec3(1.0, 0.97, 0.92), vec3(1.0, 0.72, 0.42), smoothstep(0.15, 0.85, x));
  float opacity = clamp(bright * 1.6, 0.0, 0.95) * edge;
  return vec4(col * bright * 3.2, opacity);
}

void main() {
  float rs = size / OUTER;               // the horizon radius, in world units
  vec3 rd = normalize(pos - eye);
  // Onto the bounding sphere (or start where the camera is, inside it). The
  // miss distance comes from a cross product: from far off, b^2 - c would
  // cancel away its precision.
  vec3 toCentre = origin - eye;
  float along = dot(toCentre, rd);
  vec3 miss = cross(toCentre, rd);
  float bound = BOUND * rs;
  float d2 = dot(miss, miss);
  if (d2 > bound * bound) discard;
  float tNear = max(0.0, along - sqrt(bound * bound - d2));
  float invRs = 1.0 / max(rs, 1e-6);
  float maxDist = readSceneDepthWorld() * invRs;
  float traveled = tNear * invRs;
  if (traveled >= maxDist) discard;
  vec3 p = (rd * tNear - toCentre) * invRs; // in horizon radii, from the centre

  vec3 n = normalize(diskNormal);
  vec3 u = normalize(ortho(n));
  vec3 v = cross(n, u);

  // The photon orbit: d2p/dt2 = -1.5 h^2 p / r^5, h = |p x dir| (constant)
  vec3 dir = rd;
  vec3 hv = cross(p, dir);
  float h2 = dot(hv, hv);

  // Distance- and impact-adaptive step budget: full precision up close and
  // near the photon sphere, coarser steps for distant or wide-miss rays.
  float camDistRs = length(toCentre) * invRs;
  float impactRs = sqrt(d2) * invRs;
  float distT = smoothstep(35.0, 400.0, camDistRs);
  float missT = smoothstep(3.2, BOUND, impactRs);
  float relax = max(distT, missT * 0.75);
  int maxSteps = int(mix(float(STEPS), 64.0, relax) + 0.5);
  float stepScale = mix(0.09, 0.15, relax);
  float minDt = mix(0.03, 0.14, relax);

  vec3 emit = vec3(0.0);
  float trans = 1.0;
  float glow = 0.0;
  bool captured = false;
  float side = dot(p, n);

  for (int i = 0; i < maxSteps; i++) {
    if (traveled >= maxDist) break;
    float r2 = dot(p, p);
    if (r2 < 1.0) { captured = true; break; }
    float r = sqrt(r2);
    if (r > OUTER && dot(p, dir) > 0.0) break;
    if (trans < 0.01) break;

    // Smaller steps near the hole, where the path bends most; keep full
    // precision in the narrow photon-sphere band.
    bool nearPhoton = abs(r - PHOTON) < 0.45;
    float dt = nearPhoton ? clamp(0.09 * r, 0.03, 0.9) : clamp(stepScale * r, minDt, 0.9);
    float rem = maxDist - traveled;
    bool hitScene = (dt >= rem);
    if (hitScene) dt = rem;
    float r5 = r2 * r2 * r;
    vec3 acc = (-1.5 * h2 / r5) * p;
    vec3 np = p + dir * dt + 0.5 * acc * dt * dt;
    dir = normalize(dir + acc * dt);

    // The photon ring: light skimming the photon sphere
    if (nearPhoton) {
      float ringOff = (r - PHOTON) / 0.09;
      glow += dt * exp(-ringOff * ringOff);
    }

    // Crossing the disk plane between p and np (within maxDist)
    float nside = dot(np, n);
    if (side * nside < 0.0) {
      float k = side / (side - nside);
      vec4 d = disk(mix(p, np, k), n, u, v, dir);
      emit += trans * d.rgb * d.a;
      trans *= 1.0 - d.a;
    }
    side = nside;
    p = np;
    traveled += dt;
    if (hitScene) break;
  }

  float flicker = 0.85 + 0.15 * sin(time * 7.3 + seed) * (1.0 - strength);
  // The ring is light that got away: none inside the shadow
  if (!captured) emit += trans * vec3(1.0, 0.96, 0.9) * glow * 0.9;
  emit *= strength * flicker;

  // Inside the shadow the hole hides what is behind it; elsewhere only the
  // disk and the ring cover it
  float a = captured ? 1.0 : clamp(1.0 - trans + max(max(emit.r, emit.g), emit.b) * 0.5, 0.0, 1.0);
  if (a < 0.002) discard;
  outColor = vec4(emit / max(a, 0.002), a);
}
