#include fragment
#include loading_noise

/* The star of the loading screens (`UI/LoadingBodies.lua`): boiling cells
   and dark spots, dimmer toward its edge, with a streaming corona round it.
   Its heat (0..1) takes it from a dark ember with glowing cracks to full
   light. Out comes premultiplied colour; the corona adds to what is behind. */

in vec2 bodyAt;
flat in vec4 bodyLook;
flat in vec4 bodyLight;
flat in vec4 bodyMisc;

void main() {
  float heat = bodyLook.x;
  float time = bodyMisc.x;
  float reach = bodyMisc.w;
  float r = length(bodyAt);
  vec3 c = vec3(0.0);
  float a = 0.0;

  if (r < 1.0) {
    float mu = sqrt(1.0 - r * r);
    vec2 spun = turned(vec2(bodyAt.x, mu), time * 0.03);
    vec3 n = vec3(spun.x, bodyAt.y, spun.y);
    vec3 w = vec3(turnedFbm(n * 3.0 + time * 0.03, 4), turnedFbm(n * 3.0 + 7.0 - time * 0.02, 4), turnedFbm(n * 3.0 + 13.0, 4));
    float gas = turnedFbm(n * 9.0 + w * 2.4 + time * 0.05, 5);
    float cell = turnedFbm(n * 34.0 + w * 4.0 + time * 0.12, 3);
    float vein = 1.0 - pow(abs(turnedFbm(n * 4.0 + w * 2.0 + time * 0.02, 5) * 2.0 - 1.0), 0.55);
    float spot = smoothstep(0.66, 0.76, turnedFbm(n * 2.6 + 3.0 + w * 0.5, 4));
    float glow = (0.40 + gas * 0.36 + cell * 0.24 + vein * 0.10 - spot * 0.3) * mix(0.62, 1.05, pow(mu, 0.6));
    float crack = smoothstep(0.72, 0.98, vein + cell * 0.18) * 0.55 * smoothstep(0.0, 0.35, heat);
    float e = mix(crack, glow, smoothstep(0.2, 0.95, heat));
    c = mix(vec3(0.018, 0.007, 0.006), vec3(0.9, 0.13, 0.015), smoothstep(0.02, 0.42, e));
    c = mix(c, vec3(1.0, 0.47, 0.1), smoothstep(0.36, 0.62, e));
    c = mix(c, vec3(1.0, 0.9, 0.7), smoothstep(0.56, 0.84, e));
    c *= mix(1.0, 1.35, heat);
    c += vec3(1.0, 0.4, 0.12) * pow(1.0 - mu, 3.0) * 0.8 * heat;
    a = 1.0 - smoothstep(1.0 - 1.5 * bodyMisc.z, 1.0, r);
    c *= a;
  }

  if (a < 1.0) {
    float d = max(0.0, r - 1.0);
    vec3 q = vec3(bodyAt / max(r, 0.001) * 2.2, 0.0);
    float ray = turnedFbm(q * 1.6 + vec3(0.0, 0.0, r * 0.5 - time * 0.05), 4);
    float fine = turnedFbm(q * 7.0 + vec3(0.0, 0.0, r * 0.9 - time * 0.08), 3);
    float corona = exp(-d * 7.0) * 0.75 + exp(-d * 1.7) * 0.65 * ray + pow(max(0.0, 1.0 - r / reach), 3.0) * 0.18;
    corona *= 0.55 + 0.63 * ray + 0.25 * fine;
    float flare = smoothstep(0.56, 0.72, turnedFbm(vec3(bodyAt * 3.4, time * 0.05), 4)) * exp(-d * 16.0) * 0.7;
    vec3 tint = mix(vec3(1.0, 0.34, 0.08), vec3(1.0, 0.78, 0.5), exp(-d * 5.0)) * mix(vec3(1.0, 0.3, 0.12), vec3(1.0), heat);
    float edge = 1.0 - smoothstep(reach * 0.55, reach * 0.98, r);
    c += (tint * corona + vec3(1.0, 0.25, 0.06) * flare) * (1.0 - a) * edge * heat * heat;
  }
  outColor = vec4(c, a) * bodyMisc.y;
}
