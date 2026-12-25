#include fragment
#include gamma
#include draw_block
#include scene_depth
#include rift

// The Window (Deep Rifts): a round opening onto somewhere else, under another
// sky. The stars crowd round its edge and crystals circle it. As the rift
// wakes it widens, brightens, and something comes up to the glass.

const int CRYSTALS = 30;

// The other sky: rust and gold gas, and too many stars
vec3 elsewhere(vec3 d) {
  vec3 q = d * 1.9 + vec3(seed, 7.0, 3.0);
  float w = fbm(q);
  float gas = smoothstep(0.38, 0.75, fbm2(q * 1.5 + w * 2.2));
  float vein = 1.0 - abs(2.0 * fbm2(q * 2.3 + w * 1.4) - 1.0);
  vein *= vein * vein;
  vec3 c = vec3(0.010, 0.005, 0.009) + vec3(0.30, 0.10, 0.045) * gas * gas + vec3(0.55, 0.33, 0.17) * vein * vein * gas * 0.6;
  c *= 0.4 + smoothstep(0.25, 0.7, vnoise(q * 3.0 + 8.0));
  return c + vec3(1.0, 0.82, 0.62) * (riftStars(d, 45.0, 0.12) + 0.5 * riftStars(d, 95.0, 0.14)) * 1.6;
}

// Something on the other side, against the light: how far p is outside it
float shape(vec2 p) {
  float body = length((p - vec2(0.0, 0.30)) * vec2(1.0, 0.62)) - 0.14 - 0.05 * vnoise(vec3(p * 7.0, seed));
  float down = 0.28 - p.y;
  if (down > 0.0) {
    for (int i = 0; i < 8; i++) {
      float f = float(i);
      float x = p.x - (f - 3.5) * (0.035 + 0.12 * pow(down, 1.3))
              - 0.08 * sin(p.y * 5.0 + f * 2.3 + time * 0.5) * smoothstep(0.0, 0.5, down);
      float limb = abs(x) - 0.026 * (1.0 - smoothstep(0.4, 1.15, down));
      body = min(body, down < 1.2 ? limb : 1.0);
    }
  }
  return body;
}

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
  float R = (0.62 + 0.14 * restless + 0.012 * restless * beat + 0.10 * flash) * smoothstep(0.0, 0.7, strength);
  float dist2 = dot(ro, ro);
  bool inside = dist2 < R * R;
  vec3 col = vec3(0.0);
  float a = 0.0, hit = far;
  float b2 = dist2 - mid * mid;
  if (inside || (b2 < R * R && mid > 0.0)) {
    float half_ = sqrt(max(R * R - b2, 0.0));
    float t = inside ? 0.0 : mid - half_;
    // A ship that has come in through it is seen against the other sky
    if (mid + half_ < far) {
      hit = inside ? far : t;
      float k = inside ? 0.0 : clamp(sqrt(max(b2, 0.0)) / R, 0.0, 1.0);
      vec3 n = inside ? -d : normalize(ro + d * t);
      vec3 toward = inside ? vec3(0.0) : -close_ / max(reach, 1e-4);
      vec3 through = normalize(d - n * 1.3 * k * k * k + toward * 1.1 * k);
      float slow = time * 0.012;
      through.xz = mat2(cos(slow), -sin(slow), sin(slow), cos(slow)) * through.xz;
      vec3 other = elsewhere(through) * (0.55 + 0.75 * restless);
      other *= mix(1.0, 0.12, smoothstep(0.72, 1.0, k));
      // It keeps its face to whoever looks in
      float seen = smoothstep(0.45, 0.85, restless);
      if (seen > 0.0 && !inside) {
        vec3 to = -normalize(ro);
        vec3 sx = normalize(cross(abs(to.y) < 0.9 ? vec3(0.02, 1.0, 0.03) : vec3(1.0, 0.0, 0.0), to));
        vec3 sy = cross(to, sx);
        vec2 p = vec2(dot(close_, sx), dot(close_, sy)) / R * (1.0 - 0.18 * k * k);
        p += vec2(0.16 * sin(time * 0.11 + seed), 0.05 * sin(time * 0.17) - 0.05);
        other = mix(other, vec3(0.004, 0.002, 0.004), smoothstep(0.03, -0.015, shape(p)) * seen * 0.97);
      }
      float arc = pow(max(dot(n, sun), 0.0), 2.0);
      other += starColor * arc * pow(k, 22.0) * 0.55;
      other += vec3(0.90, 0.60, 0.42) * pow(k, 16.0) * (0.10 + 0.16 * restless);
      col = other;
      a = 1.0;
    }
  } else if (mid > 0.0 && mid < far) {
    // The sky outside is drawn round it, and lets go further out
    vec3 toward = -close_ / max(reach, 1e-4);
    float x = reach / max(R, 1e-3);
    float bent = smoothstep(2.7, 1.5, x);
    if (bent > 0.0) {
      col = riftSky(normalize(rd + F * toward * 0.55 / (x * x) * bent)) * bent;
      col *= mix(0.15, 1.0, smoothstep(1.0, 1.05, x));
      a = bent;
    }
    vec3 glow = vec3(0.95, 0.66, 0.48) * exp(-(x - 1.0) * 8.0) * (0.025 + 0.07 * restless) * smoothstep(0.0, 0.5, strength);
    col += glow;
    a = max(a, glow.x);
  }

  float near = hit;
  if (near > mid - RIFT_BOUND) {
    int count = int(ceil(float(CRYSTALS) * crust));
    float drift = time * 0.015 + churn * 0.04;
    for (int i = 0; i < count; i++) {
      vec3 h = hash33(vec3(float(i), seed, 21.0)), k = hash33(vec3(float(i), seed, 27.0));
      float r = 0.95 + 0.75 * h.y * h.y, an = (float(i) + h.x) / float(CRYSTALS) * 6.2831853 + drift / r;
      // Most in one ring, a few out of it, so there is something from any side
      vec3 c = vec3(cos(an) * r, 0.14 * (h.z - 0.5), sin(an) * r);
      float tilt = i % 4 == 0 ? 3.0 * (k.z - 0.5) : 0.0;
      c.yz = mat2(cos(tilt), -sin(tilt), sin(tilt), cos(tilt)) * c.yz;
      vec3 n;
      float l = (0.035 + 0.12 * k.y * k.y * k.y) * riftLeft(i, CRYSTALS);
      float t = riftCrystal(ro, d, c, normalize(k - 0.5), l, l * (0.17 + 0.13 * k.x), n);
      if (t > 0.0 && t < near) {
        near = t;
        col = riftCrystalColor(ro + d * t, n, d, sun, vec3(1.0, 0.62, 0.40) * (0.06 + 0.30 * restless));
        a = 1.0;
      }
    }
  }

  outColor = riftOut(col, a, mid > far ? 9.0 : reach);
  if (outColor.a < 0.002) discard;
}
