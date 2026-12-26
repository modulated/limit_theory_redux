#ifndef include_loading_noise
#define include_loading_noise

/* Noise for the loading screens' star, planets and sky (`UI/LoadingBodies.lua`).
   A lattice hash on whole numbers, so every graphics card draws the same
   continents and bands, and a fractal sum that turns the axes from one octave
   to the next to hide the lattice. */

float latticeHash(ivec3 q) {
  uint h = uint(q.x) * 374761393u + uint(q.y) * 668265263u + uint(q.z) * 2147483647u;
  h = (h ^ (h >> 13u)) * 1274126177u;
  h ^= h >> 16u;
  return float(h & 0xffffffu) / 16777215.0;
}

float latticeNoise(vec3 x) {
  ivec3 i = ivec3(floor(x));
  vec3 f = fract(x);
  f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  return mix(mix(mix(latticeHash(i), latticeHash(i + ivec3(1, 0, 0)), f.x),
                 mix(latticeHash(i + ivec3(0, 1, 0)), latticeHash(i + ivec3(1, 1, 0)), f.x), f.y),
             mix(mix(latticeHash(i + ivec3(0, 0, 1)), latticeHash(i + ivec3(1, 0, 1)), f.x),
                 mix(latticeHash(i + ivec3(0, 1, 1)), latticeHash(i + ivec3(1, 1, 1)), f.x), f.y), f.z);
}

float turnedFbm(vec3 p, int octaves) {
  float a = 0.5;
  float sum = 0.0;
  float weight = 0.0;
  for (int i = 0; i < octaves; i++) {
    sum += a * latticeNoise(p);
    weight += a;
    a *= 0.52;
    p = p.yzx * 2.03 + 17.3;
  }
  return sum / weight;
}

/* `v` turned by `a` radians. */
vec2 turned(vec2 v, float a) {
  float c = cos(a);
  float s = sin(a);
  return vec2(c * v.x + s * v.y, c * v.y - s * v.x);
}

#endif
