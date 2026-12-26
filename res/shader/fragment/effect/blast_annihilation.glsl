#include blast
// Annihilation: remnant and matter unmake each other. A black ball eats the
// ship in four surges, snaps shut, a breath is held, then everything it took
// comes back as light.
const float BOUND = 2.5;
const float SHUT = 2.25; // Config.weapons.deathBlast.annihilation
const float LIGHT = 2.62;

// The ball's radius, in the hull's half-lengths
float swollen() {
  float R = 0.12 * (1.0 - exp(-12.0 * AGE)) + 0.12 * (1.0 - exp(-9.0 * max(AGE - 0.55, 0.0)))
          + 0.17 * (1.0 - exp(-8.0 * max(AGE - 1.1, 0.0))) + 0.25 * (1.0 - exp(-7.0 * max(AGE - 1.62, 0.0)));
  return R * HULL;
}

float hole() {
  float shiver = 1.0 + 0.018 * sin(AGE * 37.0) * smoothstep(0.2, 2.2, AGE);
  return swollen() * shiver * (1.0 - smoothstep(SHUT, SHUT + 0.17, AGE)) * 0.95;
}

vec3 oil(float x) { return 0.5 + 0.5 * cos(6.2832 * (x + vec3(0.02, 0.30, 0.62))); }

void volume(vec3 p, inout vec3 em, inout float ext) {
  float t = AGE - LIGHT;
  if (t < 0.0 || t > 2.6) return;
  float R = 0.2 + 1.9 * (1.0 - exp(-1.5 * t));
  vec3 q = p / R;
  float r = length(q);
  if (r > 1.1) return;
  float a = abs(N(q * 4.0 + 2.0 + SEED) - 0.5), b = abs(N(q * 4.3 + vec3(9.0, 3.0, 7.0)) - 0.5);
  float web = exp(-(a * a + b * b) * 420.0);
  float a2 = abs(N(q * 8.0 + 4.0) - 0.5), b2 = abs(N(q * 8.6 + vec3(1.0, 8.0, 5.0) + SEED) - 0.5);
  web += 0.6 * exp(-(a2 * a2 + b2 * b2) * 300.0);
  em += mix(vec3(2.4, 2.3, 2.8), oil(r * 0.9 + N(q * 3.0) * 0.5 + t * 0.15) * vec3(1.2, 0.75, 2.1), smoothstep(0.0, 0.7, t))
      * web * (1.0 - smoothstep(0.75, 1.1, r)) * 9.0 * exp(-t * 1.25);
}

vec4 glare() { return vec4(0.8, 0.75, 1.4, 13.0 * after(AGE, LIGHT, 2.4)); }

// The ball's skin: a bright rim, and colours crawling over the black
vec3 skin(vec3 ro, vec3 rd, float tm, float R, float sd) {
  float t = -dot(ro, rd);
  float b = length(ro + rd * t);
  if (b > R * 1.35 || R < 0.004) return vec3(0.0);
  float z = sqrt(max(R * R - b * b, 0.0));
  if (t - z > tm + 0.02) return vec3(0.0);
  float x = b / R;
  vec3 n = (ro + rd * (t - z)) / R;
  float rim = exp(-pow((x - 1.0) / max(0.045, gPixel * t / R), 2.0)) * 2.4 + pow(x, 7.0) * step(x, 1.0) * 0.7;
  float web = smoothstep(0.05, 0.0, abs(N(n * 4.0 + sd + AGE * 0.9) - 0.5)) * step(x, 1.0) * 0.55;
  return oil(x * 1.3 + N(n * 2.0 + AGE * 0.7 + sd) * 0.8) * vec3(0.95, 0.7, 1.7) * (rim * 0.8 + web) + vec3(rim * 0.42);
}

// Charged tracks curling away from the point: matter one way, antimatter the other
vec3 tracks(vec3 ro, vec3 rd, float tm, float t) {
  vec3 s = vec3(0.0);
  for (int i = 0; i < 16; i++) {
    float f = float(i);
    vec3 n = normalize(pick(f * 4.3 + 21.0 + SEED) + 1e-3);
    float dn = dot(rd, n);
    if (abs(dn) < 0.12) continue;
    float q = -dot(ro, n) / dn;
    if (q < 0.0 || q > tm) continue;
    vec3 p = ro + rd * q, u = normalize(cross(n, vec3(0.2, 0.9, 0.4))), v = cross(n, u);
    vec2 w = vec2(dot(p, u), dot(p, v));
    float r = length(w), most = (1.0 + 0.9 * fract(f * 0.618)) * (1.0 - exp(-3.2 * t));
    if (r > most || r < 1e-3) continue;
    float bend = asin(clamp(r / (2.4 * (0.22 + 0.55 * fract(f * 0.37 + 0.3))), -1.0, 1.0));
    float W = max(0.0035, gPixel * q * 0.9);
    float bright = (0.55 + 0.45 * step(0.35, fract(r * 13.0 - t * 2.0)))
                 * (0.5 + 1.6 * exp(-pow((r - most) / 0.10, 2.0))) * smoothstep(0.0, 0.12, r) * 0.0035 / W;
    for (int j = 0; j < 2; j++) {
      float off = atan(j == 0 ? w.y : -w.y, w.x) - bend;
      if (cos(off) < 0.0) continue;
      float d = abs(sin(off)) * r;
      s += (j == 0 ? vec3(0.7, 0.95, 2.1) : vec3(1.9, 0.65, 1.5)) * exp(-d * d / (W * W)) * bright;
    }
  }
  return s * exp(-t) * 2.6;
}

vec3 sheen(vec3 ro, vec3 rd, float tm) {
  vec3 s = vec3(0.0), c = vec3(0.0);
  float R = hole() / 0.95;
  if (R > 0.0) {
    s += skin(ro, rd, tm, R, SEED);
    s += star(ro, rd, c, 0.16 * HULL, tm + 0.4) * vec3(0.9, 0.85, 1.4) * exp(-AGE * 13.0) * 2.4;
    // Each surge throws a skin off
    for (int k = 1; k < 4; k++) {
      float z = AGE - 0.55 * float(k) + 0.008 * float(k * k);
      if (z > 0.0 && z < 1.0) s += skin(ro, rd, 99.0, R * (1.0 + 0.30 * (1.0 - exp(-6.0 * z))), SEED + float(k) * 5.0) * exp(-z * 6.0) * 0.8;
    }
  }
  if (AGE > SHUT && AGE < LIGHT) s += star(ro, rd, c, 0.045, 99.0) * vec3(0.9, 0.8, 1.6) * (1.2 + 0.5 * sin(AGE * 90.0));
  float t = AGE - LIGHT;
  if (t <= 0.0) return s;
  vec3 all = vec3(0.0, 1.0, 0.0);
  s += star(ro, rd, c, 0.30 + 0.55 * exp(-t * 20.0), 99.0) * vec3(1.0, 0.97, 1.15) * exp(-t * 5.0) * 5.0;
  s += streak(ro, rd, c, 0.42, 0.012) * vec3(0.8, 0.65, 1.6) * exp(-t * 3.6) * 2.4;
  s += tracks(ro, rd, tm, t);
  s += shockShell(ro, rd, tm, 3.4 * (1.0 - exp(-1.8 * t)), 0.02, vec3(0.82, 0.70, 1.24) * 1.1 * exp(-t * 2.0));
  s += sparks(ro, rd, tm, c, t, 4.5, 1.6, SEED + 3.0, vec3(1.9, 1.8, 2.4), vec3(0.8, 0.25, 1.5), all, 0.0) * 1.2;
  s += sparks(ro, rd, tm, c, t, 1.6, 2.6, SEED + 7.0, vec3(1.6, 1.5, 2.2), vec3(0.5, 0.2, 1.2), all, 0.0);
  return s;
}
#include blast_march
