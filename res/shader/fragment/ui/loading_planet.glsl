#include fragment
#include loading_noise

/* A planet of the loading screens (`UI/LoadingBodies.lua`), seen as a disc
   and shaded as a globe: a cratered rock (0), an ocean world with clouds (1)
   or a banded giant (2), lit from one side, with its air along the edge and,
   if it has one, a ring that throws its shadow on it and takes the planet's.
   Out comes premultiplied colour. */

in vec2 bodyAt;
flat in vec4 bodyLook;
flat in vec4 bodyLight;
flat in vec4 bodyMisc;

const float kLean = 0.34; // how far the pole leans toward the viewer
const float kRingIn = 1.38;
const float kRingOut = 2.32;

float seed;
float time;

vec3 tone(vec3 c) {
  c = max(c, vec3(0.0));
  return pow(c / (1.0 + c * 0.35), vec3(1.0 / 2.2));
}

float craters(vec3 p) {
  float h = 0.0;
  for (int k = 0; k < 2; k++) {
    vec3 cell = floor(p);
    vec3 f = p - cell;
    for (int a = -1; a <= 1; a++) {
      for (int b = -1; b <= 1; b++) {
        for (int c = -1; c <= 1; c++) {
          ivec3 q = ivec3(cell) + ivec3(a, b, c);
          vec3 d = vec3(float(a), float(b), float(c))
            + vec3(latticeHash(q), latticeHash(q + ivec3(91)), latticeHash(q + ivec3(47))) - f;
          float r = 0.18 + 0.3 * latticeHash(q + ivec3(13));
          float l = length(d) / r;
          float lip = smoothstep(0.75, 1.0, l) * (1.0 - smoothstep(1.0, 1.45, l)) * 0.5;
          float bowl = (1.0 - smoothstep(0.3, 0.95, l)) * 0.6;
          h += (lip - bowl) * r / float(k + 1);
        }
      }
    }
    p = p * 2.3 + 5.0;
  }
  return h;
}

float rockHeight(vec3 v) {
  return turnedFbm(v * 3.0 + seed, 5) * 0.8 + craters(v * 2.2 + seed) * 0.5;
}

float landHeight(vec3 v) {
  float w = turnedFbm(v * 1.6 + seed + 4.0, 3);
  return turnedFbm(v * 2.0 + seed + w * 1.6, 6);
}

float heightAt(vec3 v, bool rock) {
  return rock ? rockHeight(v) : landHeight(v);
}

/* The ring at `r` planet radii: its colour and how solid it is. */
vec4 ringAt(float r) {
  float a = smoothstep(kRingIn - 0.03, kRingIn + 0.04, r) * (1.0 - smoothstep(kRingOut - 0.04, kRingOut + 0.04, r));
  if (a <= 0.0) {
    return vec4(0.0);
  }
  float b = 0.35 + 0.65 * latticeNoise(vec3(r * 16.0, seed, 1.0)) * (0.6 + 0.8 * latticeNoise(vec3(r * 60.0, seed, 2.0)));
  b *= 1.0 - 0.85 * (1.0 - smoothstep(0.015, 0.035, abs(r - 1.98)));
  b *= mix(0.35, 1.0, smoothstep(1.45, 1.65, r));
  return vec4(mix(vec3(0.55, 0.43, 0.32), vec3(0.86, 0.77, 0.64), b), clamp(a * b * 1.1, 0.0, 1.0));
}

void main() {
  float kind = bodyLook.x;
  seed = bodyLook.y;
  time = bodyMisc.x;
  bool rock = kind < 0.5;
  bool giant = kind > 1.5;
  bool ringed = bodyLight.w > 0.5;

  vec2 p = turned(bodyAt, bodyLook.z);
  vec3 toLight = normalize(bodyLight.xyz);
  toLight = vec3(turned(toLight.xy, bodyLook.z), toLight.z);

  float r = length(p);
  float px = bodyMisc.z;
  float cover = 1.0 - smoothstep(1.0 - px, 1.0 + 0.5 * px, r);
  vec3 air = rock ? vec3(0.0) : giant ? vec3(0.85, 0.68, 0.48) : vec3(0.28, 0.55, 1.0);
  vec3 axis = vec3(0.0, cos(kLean), sin(kLean));
  vec4 col = vec4(0.0);

  if (cover > 0.0) {
    vec3 n = vec3(p, sqrt(max(0.0, 1.0 - r * r)));
    // The point on the globe itself: the lean and the spin taken off
    vec2 lean = turned(n.yz, -kLean);
    vec2 spun = turned(vec2(n.x, lean.y), bodyLook.w);
    vec3 v = vec3(spun.x, lean.x, spun.y);
    float lat = abs(v.y);
    vec3 surface = n;
    vec3 albedo;
    float sea = 0.0;
    float cloud = 0.0;

    if (!giant) {
      float e = 0.012;
      float h = heightAt(v, rock);
      vec3 tx = normalize(cross(vec3(0.0, 1.0, 0.01), v));
      vec3 ty = cross(v, tx);
      float hx = heightAt(normalize(v + tx * e), rock) - h;
      float hy = heightAt(normalize(v + ty * e), rock) - h;
      float land = 1.0;
      if (rock) {
        albedo = mix(vec3(0.16, 0.14, 0.13), vec3(0.46, 0.42, 0.38), smoothstep(0.2, 0.75, h + 0.2 * turnedFbm(v * 9.0, 3)));
      } else {
        land = smoothstep(0.505, 0.52, h);
        float dry = turnedFbm(v * 3.0 + 31.0, 4);
        vec3 water = mix(vec3(0.006, 0.03, 0.085), vec3(0.02, 0.13, 0.2), smoothstep(0.40, 0.51, h));
        vec3 ground = mix(vec3(0.05, 0.11, 0.035), vec3(0.34, 0.25, 0.13),
          smoothstep(0.42, 0.6, dry + 0.25 * (0.5 - lat) * (1.0 - lat)));
        ground = mix(ground, vec3(0.3, 0.27, 0.24), smoothstep(0.6, 0.7, h));
        albedo = mix(water, ground, land);
        albedo = mix(albedo, vec3(0.8, 0.86, 0.92), smoothstep(0.80, 0.88, lat + 0.16 * (h - 0.5)));
        sea = 1.0 - land;
        float swirl = turnedFbm(v * 2.2 + vec3(time * 0.006, 0.0, 9.0), 3);
        cloud = smoothstep(0.47, 0.72, turnedFbm(v * vec3(3.0, 5.0, 3.0) + swirl * 3.2 + vec3(0.0, 0.0, time * 0.01), 6));
      }
      vec3 slope = (tx * hx + ty * hy) / e * (rock ? 0.32 : 0.16) * land;
      vec3 w = normalize(v - slope);
      vec2 back = turned(w.xz, -bodyLook.w);
      vec2 up = turned(vec2(w.y, back.y), kLean);
      surface = vec3(back.x, up.x, up.y);
    } else {
      float w = turnedFbm(vec3(v.x * 2.0, v.y * 7.0, v.z * 2.0) + seed, 5) - 0.5;
      float w2 = turnedFbm(vec3(v.x * 6.0, v.y * 22.0, v.z * 6.0) + seed + w * 2.5 + vec3(time * 0.01, 0.0, 0.0), 5) - 0.5;
      float y = v.y + w * 0.07 + w2 * 0.045;
      float band = turnedFbm(vec3(1.3, y * 6.5, seed), 4);
      float fine = latticeNoise(vec3(4.0, y * 24.0, seed));
      albedo = mix(vec3(0.42, 0.24, 0.13), vec3(0.86, 0.72, 0.53), smoothstep(0.28, 0.68, band));
      albedo = mix(albedo, vec3(0.93, 0.86, 0.74), smoothstep(0.55, 0.9, fine) * 0.45);
      albedo *= 0.86 + 0.5 * (w2 + 0.25);
      // Its great storm
      vec3 d = (v - normalize(vec3(0.55, -0.32, 0.75))) * vec3(1.0, 1.9, 1.0);
      float stormAt = length(d) / 0.26;
      vec3 storm = vec3(0.62, 0.25, 0.13) * (1.0 + 0.25 * sin(stormAt * 11.0 + w * 18.0));
      albedo = mix(albedo, storm, (1.0 - smoothstep(0.65, 1.0, stormAt)) * 0.85);
      albedo = mix(albedo, albedo * vec3(0.55, 0.62, 0.72), smoothstep(0.7, 1.0, lat));
    }

    float facing = dot(n, toLight);
    float soft = rock ? 0.03 : 0.12;
    float lit = max(0.0, dot(surface, toLight)) * smoothstep(-soft, soft * 1.5, facing);
    // Low light goes red through the air
    vec3 dusk = rock ? vec3(1.0) : mix(vec3(1.0, 0.42, 0.18), vec3(1.0), smoothstep(0.0, 0.32, facing));
    vec3 c = albedo * lit * dusk;
    if (sea > 0.0) {
      vec3 halfway = normalize(toLight + vec3(0.0, 0.0, 1.0));
      c += vec3(1.0, 0.9, 0.75) * pow(max(0.0, dot(n, halfway)), 70.0) * 0.55 * sea * smoothstep(0.0, 0.2, facing) * (1.0 - cloud);
    }
    if (cloud > 0.0) {
      c = mix(c * (1.0 - 0.35 * cloud),
        vec3(0.88, 0.9, 0.94) * smoothstep(-0.08, 0.35, facing) * dusk * (0.55 + 0.45 * cloud), cloud * 0.9);
    }
    if (ringed) {
      float k = -dot(n, axis) / dot(toLight, axis);
      if (k > 0.0) {
        c *= 1.0 - 0.75 * ringAt(length(n + toLight * k)).a;
      }
    }
    float mu = max(0.0, n.z);
    c *= giant ? mix(0.55, 1.0, mu) : mix(0.75, 1.0, mu);
    c += air * pow(1.0 - mu, 3.0) * smoothstep(-0.25, 0.55, facing) * (giant ? 0.35 : 0.95);
    c += albedo * vec3(0.0012, 0.002, 0.0035);
    col = vec4(c * (giant ? 1.25 : rock ? 1.7 : 2.0), 1.0) * cover;
  }

  // The air past the edge
  if (r > 1.0 - 2.0 * px && !rock) {
    float side = dot(p / r, toLight.xy);
    vec3 glow = mix(vec3(1.0, 0.5, 0.25), air, smoothstep(-0.1, 0.4, side)) * exp(-max(0.0, r - 1.0) / 0.04);
    glow *= smoothstep(-0.35, 0.7, side) * (giant ? 0.10 : 0.8) * (1.0 - cover);
    col.rgb += glow * 1.1;
    col.a += dot(glow, vec3(0.33)) * 0.5;
  }
  col.rgb = tone(col.rgb);

  if (ringed) {
    float ringR = length(vec2(p.x, p.y / sin(kLean)));
    vec4 ring = ringAt(ringR);
    bool front = p.y < 0.0;
    if (ring.a > 0.0 && (front || cover < 1.0)) {
      vec3 at = vec3(p, -p.y / tan(kLean));
      float along = dot(at, toLight);
      float shade = along < 0.0 ? smoothstep(0.96, 1.03, length(at - along * toLight)) : 1.0;
      vec3 c = tone(ring.rgb * (0.35 + 0.65 * abs(dot(toLight, axis))) * shade * 0.95 + 0.0006);
      float a = ring.a * (front ? 1.0 : 1.0 - cover);
      col = vec4(c * a + col.rgb * (1.0 - a), a + col.a * (1.0 - a));
    }
  }
  outColor = col * bodyMisc.y;
}
