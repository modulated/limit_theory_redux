#ifndef include_nebula_shapes
#define include_nebula_shapes

#include math
#include noise

/* --- Nebula shapes -----------------------------------------------------------
    Great clouds with a form of their own, for gen/nebula to weave its gas
    into (it declares the parameters they read):
      - an arc: a front that hot stars push into cold gas. Bright and sharp on
        the side they push to, feathering away behind for a long way. From a
        nearly straight ridge to a whole ring.
      - a cavern: a cloud lit from inside. A blazing heart in the bowl its stars
        have hollowed out, bright walls to that, a tongue of dust reaching in,
        and long faint veils all round.
      - a butterfly: what a dying star threw off, two lobes from a dark waist,
        brightest at their walls.
    Gas is dense in the manner turbulence leaves it: the logarithm of it is
    noise, so there is a long soft gradient and few bright places. Dust in
    front dims it and reddens it.
----------------------------------------------------------------------------- */

vec3 cornerGrad(vec3 c) {
  return pcgHash33(c) * 2.0 - 1.0;
}

// Gradient noise, about -1..1
float gradNoise(vec3 p) {
  vec3 f = floor(p), i = p - f;
  vec3 u = i * i * i * (i * (i * 6.0 - 15.0) + 10.0);
  vec2 o = vec2(0.0, 1.0);
  return 1.2 * mix(
    mix(mix(dot(cornerGrad(f + o.xxx), i - o.xxx), dot(cornerGrad(f + o.yxx), i - o.yxx), u.x),
        mix(dot(cornerGrad(f + o.xyx), i - o.xyx), dot(cornerGrad(f + o.yyx), i - o.yyx), u.x), u.y),
    mix(mix(dot(cornerGrad(f + o.xxy), i - o.xxy), dot(cornerGrad(f + o.yxy), i - o.yxy), u.x),
        mix(dot(cornerGrad(f + o.xyy), i - o.xyy), dot(cornerGrad(f + o.yyy), i - o.yyy), u.x), u.y), u.z);
}

float billow(vec3 p, int octaves) {
  float a = 0.0, w = 0.5;
  for (int i = 0; i < octaves; ++i) {
    a += w * gradNoise(p);
    p = p.yzx * 2.03 + 7.1;
    w *= 0.5;
  }
  return a;
}

// Threads: bright where the noise crosses nothing, finer ones on the bright
float threads(vec3 p, int octaves) {
  float a = 0.0, w = 0.5, prev = 1.0;
  for (int i = 0; i < octaves; ++i) {
    float n = 1.0 - abs(gradNoise(p));
    n = n * n * n * n;
    a += w * n * prev;
    prev = clamp(n * 1.5, 0.0, 1.0);
    p = p.zxy * 2.07 + 3.7;
    w *= 0.62;
  }
  return a;
}

// Sheets of gas seen along their edge: a sharp rim, fading to one side only
float rims(vec3 p) {
  float a = 0.0, w = 1.0;
  for (int i = 0; i < 3; ++i) {
    float n = gradNoise(p) + 0.22 * gradNoise(p * 3.1 + 5.0) + 0.08 * gradNoise(p * 8.3 + 9.0);
    float rim = n > 0.0 ? exp(-n * 5.0) : exp(-n * n * 900.0);
    // (not all the way round: that would draw a map's contours)
    a += w * rim * smoothstep(0.0, 0.5, gradNoise(p * 0.8 + 17.0 + float(i)));
    p = p.yxz * 2.3 + 4.1;
    w *= 0.65;
  }
  return a;
}

struct Gas {
  float glow; // its light
  float hot;  // 0..1: how near what lights it
  float hue;  // -1..1: which of its colours it leans to, apart from that
  float dust; // how much is in front
};

// Turbulence: places are moved, big slow turns first
vec2 stirred(vec2 p, float z, float amount) {
  p += amount * 0.42 * vec2(billow(vec3(p * 1.1, z), 2), billow(vec3(p * 1.1, z + 31.0), 2));
  p += amount * 0.15 * vec2(billow(vec3(p * 3.7, z + 7.0), 3), billow(vec3(p * 3.7, z + 53.0), 3));
  return p;
}

Gas arc(vec2 p0, vec4 shape, float z) {
  Gas g;
  vec2 p = stirred(p0, z, 1.0);
  float R = shape.z;
  vec2 rel = p + vec2(0.0, R);
  float r = length(rel);
  vec2 way = rel / max(r, 1e-4);
  float turn = atan(rel.x, rel.y);
  float along = turn * R / shape.w;
  float wide = (0.75 + 0.45 * along) * (1.0 + 0.7 * billow(vec3(way * R * 1.3, z + 3.0), 2));
  float d = (r - R) / max(wide, 0.25);
  // (gone where its two ends meet behind a ring, for they differ, and at the
  // ring's middle, where all its rays meet in a point)
  float ends = exp(-1.3 * pow(abs(along), 3.0)) * (1.0 - smoothstep(2.2, 3.1, abs(turn))) * smoothstep(0.0, 0.6 * R, r);

  float front = d > 0.0 ? exp(-d * d / 0.012) : exp(d / 0.24);
  float halo = exp(-abs(d) / 0.42);

  float turb = billow(vec3(p * 2.2, z + 11.0), 7);
  float dense = exp(3.4 * turb);
  // Feathers: drawn out away from the front
  float feather = exp(2.2 * billow(vec3(way * R * 7.0 + 0.25 * turb, d * 0.9 + z), 5));
  float back = smoothstep(0.05, -0.7, d);
  float fine = threads(vec3(p * 3.0, z + 23.0), 6);
  float rim = rims(vec3(p * 1.9, z + 41.0));

  g.glow = ends * (front * dense * mix(1.0, feather, 0.35 + 0.5 * back) * (0.40 + 1.1 * fine + 0.75 * rim)
    + 0.10 * halo * exp(1.6 * turb));
  g.hot = ends * exp(-abs(d + 0.08) / 0.30) * smoothstep(1.1, 0.1, abs(along));
  g.hue = 1.6 * billow(vec3(p * 1.3, z + 91.0), 3);
  float lane = billow(vec3(p * 2.7 + 0.3 * turb, z + 71.0), 7);
  g.dust = ends * halo * (exp(9.0 * lane - 1.3) + 0.8 * smoothstep(0.0, 0.10, d) * exp(-max(d, 0.0) / 0.16) * exp(4.0 * lane));
  return g;
}

Gas cavern(vec2 p0, vec4 shape, float z) {
  Gas g;
  vec2 p = stirred(p0, z, 0.9);
  float r = length(p);
  vec2 way = p / max(r, 1e-4);
  float turb = billow(vec3(p * 2.4, z + 11.0), 7);
  float fine = threads(vec3(p * 3.3, z + 23.0), 6);
  float rim = rims(vec3(p * 1.7, z + 41.0));

  // The bowl: wide one way and shallow the other
  float edge = 0.62 * (1.0 + 0.45 * way.x) * (1.0 + 0.8 * billow(vec3(way * 1.4, z + 3.0), 3));
  float q = r / max(edge, 0.12);
  float wall = q > 1.0 ? exp(-(q - 1.0) / 0.10) : exp(-(1.0 - q) / 0.16);
  wall *= smoothstep(-0.25, 0.45, billow(vec3(way * 1.9, z + 61.0), 2));
  float inside = smoothstep(1.35, 0.70, q);
  float heart = exp(-r / 0.13);
  // A bar of dense gas by the heart, lit on the side it turns to it
  float off_ = p.y + 0.15 + 0.10 * billow(vec3(p * 5.0, z + 19.0), 4);
  float bar = (off_ > 0.0 ? exp(-off_ / 0.07) : exp(-off_ * off_ / 0.0002)) * exp(-pow2((p.x - 0.05) / 0.24));
  // Rays of gas, streaming out from the heart
  float ray = exp(2.0 * billow(vec3(way * 5.0 + 0.35 * turb, r * 1.3 + z), 5));

  // The veils outside, drawn out in long curved sheets
  float bent = p.x * 0.35 + 0.9 * p.y + 0.35 * sin(1.7 * p.x + z);
  float veil = exp(3.0 * billow(vec3(bent * 5.0 + 0.4 * turb, dot(p, vec2(0.9, -0.35)) * 0.9, z + 81.0), 6)) * exp(-r / 0.62);

  float dense = exp(2.7 * turb);
  float detail = 0.42 + 1.0 * fine + 0.7 * rim;
  g.glow = dense * detail * (inside * (0.30 + 0.9 * exp(-r / 0.30)) * mix(1.0, ray, 0.55) + 0.85 * wall)
    + 3.4 * heart * exp(1.8 * turb) * (0.6 + 0.8 * fine) + 1.5 * bar * dense
    + 0.20 * veil * (0.5 + fine);
  g.hot = exp(-r / 0.24) + 0.5 * bar;
  g.hue = 1.8 * billow(vec3(p * 1.2, z + 91.0), 3) + 0.5 * wall - 0.4 * smoothstep(0.9, 1.4, q);

  // The tongue of dust: from the narrow side nearly to the heart
  float lane = billow(vec3(p * 2.6 + 0.35 * turb, z + 71.0), 7);
  float u = -p.x - 0.10;
  float across = abs(p.y - 0.18 - 0.25 * u + 0.35 * billow(vec3(p * 2.1, z + 33.0), 4));
  float tongue = smoothstep(0.0, 0.35, u) * exp(-pow2(across / (0.05 + 0.22 * max(u, 0.0)))) * exp(-max(u, 0.0) / 0.6);
  g.dust = 1.9 * tongue * exp(3.5 * lane) + exp(-r / 0.8) * exp(9.0 * lane - 1.2) * smoothstep(0.03, 0.22, r);
  return g;
}

Gas butterfly(vec2 p0, float z) {
  Gas g;
  // (its middle is hardly stirred, its ends torn)
  float r0 = length(p0);
  vec2 p = mix(p0, stirred(p0, z, 1.25), smoothstep(0.0, 0.55, r0));
  p += 0.10 * smoothstep(0.05, 0.6, r0) * vec2(billow(vec3(p0 * 9.0, z + 13.0), 4), billow(vec3(p0 * 9.0, z + 29.0), 4));
  float r = length(p);
  float a = abs(p.x), side = p.x > 0.0 ? 1.0 : -1.0;
  float wall = 0.62 * pow(a, 0.62) * (1.0 + 0.9 * billow(vec3(p * 1.9, z + 3.0 + side), 5));
  float q = abs(p.y) / max(wall, 0.012);
  float lobe = q > 1.0 ? exp(-(q - 1.0) / 0.07) : 0.22 + 0.78 * exp(-(1.0 - q) / 0.20);
  float turb = billow(vec3(p * 3.0, z + 11.0), 7);
  // Streamers: along the way it was thrown
  vec2 way = p / max(r, 1e-4);
  float stream = exp(2.4 * billow(vec3(way * 8.0 + 0.3 * turb, r * 1.6 + z + side), 5));
  float fine = threads(vec3(p * 3.6, z + 23.0), 6);
  float rim = rims(vec3(p * 2.6, z + 41.0));
  float fall = exp(-r * 2.6) * smoothstep(1.35, 0.55, r + 0.5 * turb);
  float inner = exp(-r / 0.10);
  g.glow = lobe * fall * exp(3.6 * turb) * mix(1.0, stream, smoothstep(0.1, 0.5, r)) * (0.45 + 3.2 * fine + 2.6 * rim)
    + 1.6 * inner * min(lobe, 1.0) + 0.06 * exp(-r / 0.30);
  g.hot = smoothstep(0.75, 0.05, r + 0.25 * turb);
  g.hue = 0.0;
  g.dust = 5.0 * exp(-pow2((a + 0.03 * turb) / 0.022)) * exp(-pow2(p.y / 0.16)) + 0.5 * lobe * fall * exp(7.0 * billow(vec3(p * 4.0, z + 71.0), 6));
  return g;
}

void addCloud(inout vec3 light, inout vec3 through, vec3 dir, vec4 knot, vec4 shape, float own) {
  if (knot.w <= 0.0) return;
  float c = clamp(dot(knot.xyz, dir), -1.0, 1.0);
  float angle = acos(c);
  float out_ = angle / knot.w;
  if (out_ > 2.4) return;
  // Flat about its middle: distances from there are kept
  vec3 t = normalize(cross(abs(knot.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), knot.xyz));
  vec3 b = cross(knot.xyz, t);
  vec2 flat_ = vec2(dot(dir, t), dot(dir, b));
  flat_ *= out_ / max(length(flat_), 1e-5);
  float cs = cos(shape.y), sn = sin(shape.y);
  vec2 p = vec2(cs * flat_.x + sn * flat_.y, cs * flat_.y - sn * flat_.x);
  float z = 0.13 * seed + own * 37.0;

  Gas g = shape.x < 0.5 ? arc(p, shape, z) : shape.x < 1.5 ? butterfly(p, z) : cavern(p, shape, z);
  float fade = smoothstep(2.4, 1.3, out_);
  g.glow *= fade;
  // (the colours run into each other: no two parts are quite the same)
  vec3 tint = mix(colorEdge, colorBody, clamp(smoothstep(0.0, 0.9, g.glow) + 0.35 * g.hue, 0.0, 1.0));
  tint = mix(tint, colorCore, clamp(g.hot, 0.0, 1.0) * smoothstep(0.05, 1.0, g.glow));
  // Dust takes the blue first
  vec3 past = exp(-g.dust * fade * dust * vec3(0.65, 0.95, 1.25));
  light = light * past + tint * g.glow * past;
  through *= past;
}

#endif
