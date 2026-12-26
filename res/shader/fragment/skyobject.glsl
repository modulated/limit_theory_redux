/* The rare things in the sky (SkyEvents.lua), each drawn on its own quad. */

#include fragment
#include deferred
#include gamma
#include color
#include math
#include noise
#include sky_object

// A star, as the starfield draws them (starbg): `p` in radians from its middle
float starPoint(vec2 p, float light) {
  float pixel = max(length(dFdx(p)), length(dFdy(p)));
  float wide = max(0.00055, 0.62 * pixel);
  float r = length(p);
  return light * (exp(-pow2(r / wide)) * min(1.0, pow2(0.00055 / wide) * 1.6)
    + 0.020 * smoothstep(0.25, 2.0, light) * exp(-r / 0.0032));
}

// Threads of gas in a flat ring or tail
float wisps(vec2 p, float n) {
  float a = 0.0, w = 0.5;
  for (int i = 0; i < 4; ++i) {
    a += w * (1.0 - abs(2.0 * smoothNoise(vec3(p, n + float(i) * 7.0)) - 1.0));
    p = p.yx * 2.1 + 3.1;
    w *= 0.5;
  }
  return a;
}

void main() {
  int kind = int(skyDir.w + 0.5);
  vec2 p = uv * vec2(skyAlong.w, skyColor.w);
  float age = skyTime.x, share = skyTime.y, bright = skyTime.z, own = skyTime.w;
  float rim = 1.0 - smoothstep(0.7, 1.0, length(uv));
  vec3 c = vec3(0.0);
  // How much of it dust in front hides
  float behind = 1.0;

  if (kind == 1) {
    // A pulsar: a small steady star, a sharp flash each turn and a weaker one
    // between (`share`: where in the turn it is), with its beams' faint streak
    float flash = pow(0.5 + 0.5 * cos(2.0 * PI * share), 40.0) + 0.35 * pow(0.5 - 0.5 * cos(2.0 * PI * share), 60.0);
    float light = bright * (0.22 + 2.6 * flash);
    c = skyColor.rgb * starPoint(p, light);
    float beam = exp(-pow2(p.y / 0.0007)) * exp(-abs(p.x) / 0.005);
    c += skyColor.rgb * 0.05 * bright * flash * beam;
    c *= rim;
  } else if (kind == 2) {
    // A supernova: up in a minute, down over hours, and what it threw off
    float rise = smoothstep(0.0, 60.0, age);
    float glow = rise * exp(-max(0.0, age - 90.0) / 2400.0);
    vec3 hot = mix(vec3(1.0, 0.62, 0.40), skyColor.rgb, glow);
    c = hot * starPoint(p, bright * (0.05 + 15.0 * glow));
    // (a soft bloom about it, never enough to light the sky)
    c += hot * 0.10 * glow * exp(-length(p) / 0.0055);
    float grown = 0.16 + 0.60 * (1.0 - exp(-age / 9000.0));
    // (torn: it ran into thicker gas on some sides than on others)
    float torn = smoothNoise(vec3(normalize(uv + 1e-5) * 1.7, own)) + 0.5 * smoothNoise(vec3(uv * 4.0 / grown, own + 5.0));
    float r = length(uv) * mix(0.80, 1.35, torn / 1.5);
    float a = wisps(uv * 3.5 / grown, own);
    float shell = exp(-pow2((r - grown * (0.80 + 0.26 * a)) / (0.13 * grown))) * smoothstep(0.35, 1.0, torn);
    float inside = smoothstep(grown, 0.0, r);
    float there = smoothstep(300.0, 5400.0, age) * mix(1.0, 0.55, smoothstep(20000.0, 90000.0, age));
    vec3 gasColor = mix(vec3(0.20, 0.75, 0.80), vec3(0.95, 0.25, 0.18), smoothstep(0.75, 1.1, r / grown));
    c += gasColor * there * bright * (1.25 * shell * a * a + 0.08 * inside * a);
    c *= rim;
  } else if (kind == 3) {
    // A comet: its head near one end, two tails streaming to the other: the
    // straight blue one of gas and the broad pale one of dust
    float x = 0.5 * (uv.x + 0.90) / 0.95; // 0 at the head, 1 at the tail's end
    vec2 head = (uv - vec2(-0.90, 0.0)) * vec2(skyAlong.w, skyColor.w);
    float tail = step(0.0, x) * smoothstep(0.0, 0.02, x) * pow(max(0.0, 1.0 - x), 1.6);
    float stream = 0.65 + 0.55 * wisps(vec2(x * 9.0 - age * 0.012, uv.y * 7.0), own);
    float gasTail = exp(-pow2(uv.y / (0.035 + 0.10 * x))) * tail * stream;
    float bent = uv.y - 0.42 * x * x;
    float dustTail = exp(-pow2(bent / (0.05 + 0.34 * x))) * tail;
    c = vec3(0.35, 0.62, 1.00) * 0.16 * gasTail + skyColor.rgb * 0.11 * dustTail;
    float r = length(head);
    c += vec3(0.75, 0.95, 1.0) * (0.9 * exp(-r / 0.0011) + 0.14 * exp(-r / 0.0045));
    c *= bright * (1.0 - smoothstep(0.85, 1.0, abs(uv.y)));
    behind = 0.0;
  } else if (kind == 4) {
    // A meteor: a streak that runs along its path and is gone
    float at = mix(-0.9, 0.9, share);
    float back = (at - uv.x);
    float streak = step(0.0, back) * exp(-back * 3.2) * (1.0 - smoothstep(0.0, 0.03, -back));
    float thin = exp(-pow2(p.y / max(0.0006, 0.7 * length(dFdy(p)))));
    c = skyColor.rgb * bright * sin(PI * share) * 0.9 * streak * thin;
    behind = 0.0;
  } else if (kind == 5) {
    // A new star, lighting up in the gas it formed from
    float lit = smoothstep(0.0, 420.0, age);
    float stir = 1.0 + 0.25 * (1.0 - smoothstep(400.0, 1500.0, age)) * sin(age * 0.9 + 1.7 * sin(age * 0.37));
    c = skyColor.rgb * starPoint(p, bright * 2.2 * lit * stir);
    vec3 cloud = linear(texture(envMap, normalize(vertPos)).xyz);
    float swell = lit * (0.45 + 0.55 * exp(-max(0.0, age - 420.0) / 1500.0));
    c += (cloud * 1.6 + skyColor.rgb * 0.012) * swell * exp(-length(uv) * 3.4) * stir * rim;
    behind = 0.35;
  } else {
    // A flash deep in a cloud: the gas itself lights up, by its own shape
    vec3 cloud = linear(texture(envMap, normalize(vertPos)).xyz);
    float r = length(uv + 0.30 * (vec2(smoothNoise(vec3(uv * 2.5, own)), smoothNoise(vec3(uv * 2.5, own + 9.0))) - 0.5));
    c = cloud * mix(vec3(1.0), skyColor.rgb, 0.5) * bright * 2.2 * exp(-r * r * 7.0) * rim;
    behind = 0.0;
  }

  c *= mix(1.0, texture(envMap, normalize(vertPos)).w, behind);
  if (max3(c.x, c.y, c.z) < 1e-4) {
    discard;
  }
  setAlbedo(c);
  setAlpha(1.0);
}
