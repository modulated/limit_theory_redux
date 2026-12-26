#include fragment
#include math
#include draw_block
#include scene_depth

// Gatefire, burning by itself in an open ring: a tall white flame that leans
// towards somebody. A volume, marched per ray (paired with
// billboard/explosion_draw, which covers a sphere of 2.25 sizes), so it holds
// up from every side.
//   drawUser[0]: x seconds (wrapped), y the place's seed, z how high it burns 0..1
//   drawUser[1]: xyz its middle from the eye, w size (the ring's radius)
//   drawUser[2]: xyz the camera's up
//   drawUser[3]: xyz the way it leans, as long as it leans far

#define time (drawUser[0].x)
#define seed (drawUser[0].y)
#define level (drawUser[0].z)
#define origin (drawUser[1].xyz)
#define size (drawUser[1].w)
#define lean (drawUser[3].xyz)

const int STEPS = 40;
const float REACH = 1.25;

float hash13(vec3 p) {
  p = fract(p * 0.1031);
  p += dot(p, p.zyx + 31.32);
  return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
  vec3 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x),
                 mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
             mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x),
                 mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// The light the flame gives at p, in ring radii from the ring's middle
vec3 burning(vec3 p) {
  float tall = 1.55 * level;
  float h = (p.y + 0.80) / max(tall, 1e-3);
  if (h < 0.0 || h > 1.0) return vec3(0.0);
  vec2 bend = lean.xz * h * h * 0.75;
  vec3 q = vec3(p.x - bend.x, p.y, p.z - bend.y);
  // It rises slowly, and wavers more towards the tip
  vec3 up = vec3(q.x * 2.6, q.y * 1.7 - time * 0.55, q.z * 2.6) + seed;
  vec2 waver = vec2(vnoise(up) - 0.5, vnoise(up + 17.0) - 0.5) * 0.55 * h;
  vec3 lick = vec3(q.x * 6.5, q.y * 3.4 - time * 1.5, q.z * 6.5) + seed;
  waver += vec2(vnoise(lick) - 0.5, vnoise(lick + 31.0) - 0.5) * 0.42 * h;
  float r = length(q.xz + waver);
  float w = 0.40 * pow(h + 0.02, 0.42) * pow(1.0 - h, 0.72) * (0.45 + 0.55 * level);
  float x = r / max(w, 1e-3);
  float body = exp(-x * x * 2.2);
  float core = exp(-x * x * 7.0) * smoothstep(0.0, 0.18, h);
  // Hollow and faint at the foot, as a candle's flame is
  float foot = mix(0.28, 1.0, smoothstep(0.02, 0.30, h));
  vec3 rim = mix(vec3(0.50, 0.62, 1.00), vec3(1.00, 0.86, 0.62), smoothstep(0.0, 0.45, h));
  return (rim * body * 0.8 + vec3(1.00, 0.97, 0.90) * core * 4.2) * foot;
}

void main() {
  vec3 rd = normalize(pos - eye);
  vec3 ro = (eye - origin) / size;
  float mid = -dot(ro, rd);
  float miss2 = dot(ro, ro) - mid * mid;
  if (level < 0.01 || miss2 > REACH * REACH) discard;
  float half_ = sqrt(REACH * REACH - miss2);
  float from = max(mid - half_, 0.0);
  float to = min(mid + half_, readSceneDepthWorld() / size);
  if (to <= from) discard;
  float span = (to - from) / float(STEPS);
  float jitter = hash13(vec3(gl_FragCoord.xy, fract(time) * 61.0));
  vec3 c = vec3(0.0);
  for (int i = 0; i < STEPS; i++) c += burning(ro + rd * (from + (float(i) + jitter) * span));
  c *= span * 1.9 * smoothstep(0.0, 0.35, level);
  // (bright, and never a flat white patch)
  c = c / (1.0 + 0.24 * max(c.r, max(c.g, c.b)));
  if (max(c.r, max(c.g, c.b)) < 0.002) discard;
  outColor = vec4(c * 1.7, 1.0);
}
