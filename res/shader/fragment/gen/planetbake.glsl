#include fragment
#include math

/* -- Planet bake ----------------------------------------------------------------
   Fills a planet's cube maps from its recipe (PlanetRecipes.lua), one pass
   per map (`pass`):
     0 surface  RGB the albedo (square root: RGBA8 keeps the dark tones),
                A the sea (1 water, the glint)
     1 detail   RGB the object-space normal (* 0.5 + 0.5),
                A what glows of itself (square root)
     2 clouds   R the cloud cover
   `archetype` picks the generator: 0 land and sea (terrestrial), 1 arid
   (dust plains, basalt, canyons), 2 cratered (airless rock and metal),
   3 lava (a dark crust split by molten channels), 4 giant (bands and storms).
----------------------------------------------------------------------------- */

#group 2
layout(std140) uniform Params {
  vec4 genLook;   // face data written by TexGen.Cube (must stay the first three members)
  vec4 genUp;
  vec4 genSize;   // x = face size in pixels
  vec3 seedOffset; // where in the noise this planet is
  float pass;      // 0 surface, 1 detail, 2 clouds
  vec3 colDeep;    // deep sea
  float archetype;
  vec3 colShallow; // shelf sea
  float seaLevel;  // raises the sea (0 about half land)
  vec3 colSand;    // dry land
  float landScale; // continent size (1 Earth-like, more: smaller, more of them)
  vec3 colGrass;   // wet land
  float mountains; // range height (1 Earth-like)
  vec3 colForest;  // wettest land
  float moisture;  // wetter (+) or drier (-)
  vec3 colRock;    // slopes and peaks
  float iceCap;    // sine of the latitude the polar ice starts at (1 none)
  vec3 colTundra;  // cold land
  float cities;    // how much of the habitable land is lit at night (0 none)
  vec3 colSnow;    // snow and ice
  float cloudCover; // cloud cover (0 none, 1 Earth-like)
  float relief;    // bump strength of the terrain in the normal
  float frozen;    // 1: the sea is ice (no glint, cracked)
  float craters;   // crater density (0 none .. 1 saturated)
  float melt;      // how much of a lava world's crust is molten (a giant: its heat's glow)
  vec3 storm1;     // a giant's storms (planetgen/giant; 0 none)
  float bands;     // a giant's bands from equator to pole
  vec3 storm2;
  float turbulence; // how far eddies push the bands' edges about
  vec3 storm3;
  float stain;     // how strongly minerals colour a cratered world
};

#include texcube
#include planetgen/noise
#include planetgen/terrestrial
#include planetgen/craters
#include planetgen/giant

// -- Land and sea (archetype 0) -------------------------------------------------

vec3 terrestrialAlbedo(vec3 p, float lat, float h, float cont, out float sea) {
  sea = 0.0;
  vec3 alb;
  if (cont < 0.0) {
    alb = mix(colShallow, colDeep, smoothstep(0.0, 0.10, -cont));
    sea = 1.0 - frozen;
    // Frozen seas: pack ice, mottled and cracked
    float cracks = smoothstep(0.035, 0.0, abs(pgNoise(p * 7.0))) + smoothstep(0.02, 0.0, abs(pgNoise(p * 19.0)));
    alb *= mix(1.0, (0.85 + 0.3 * (pgFbm(p * 9.0, 4) * 0.5 + 0.5)) * (1.0 - 0.35 * min(cracks, 1.0)), frozen);
  } else {
    float wet = pgMoisture(p, lat, moisture);
    alb = mix(colSand, colGrass, smoothstep(0.25, 0.5, wet));
    alb = mix(alb, colForest, smoothstep(0.5, 0.75, wet));
    alb = mix(alb, colTundra, smoothstep(0.55, 0.70, lat));
    float rock = pgMountains(p, landScale, cont) * mountains;
    alb = mix(alb, colRock, clamp(smoothstep(0.25, 0.6, rock) + smoothstep(0.35, 0.55, h), 0.0, 1.0));
    alb = mix(alb, colSnow, smoothstep(0.50, 0.60, h + lat * 0.35));
    alb *= 0.85 + 0.3 * (pgFbm(p * 60.0, 4) * 0.5 + 0.5);
  }
  float ice = pgIceCap(p, lat, iceCap);
  sea *= 1.0 - ice;
  return mix(alb, colSnow, ice);
}

// The lights of the night side: clustered points near coasts, in the low
// habitable land
float terrestrialLights(vec3 p, vec3 n, float lat, float h, float cont) {
  if (cities <= 0.0 || cont < 0.0) return 0.0;
  vec3 cp = n * genSize.x * 0.35 + seedOffset;
  float pt = smoothstep(0.5, 0.0, length(fract(cp) - 0.5)) * step(0.8, pgHash(floor(cp)));
  float settle = smoothstep(0.62, 0.85, pgFbm(p * 5.0 + 2.0, 5) * 0.5 + 0.5
                 + 0.22 * smoothstep(0.08, 0.0, cont));
  settle *= smoothstep(0.30, 0.15, h) * step(lat, 0.72) * (1.0 - pgIceCap(p, lat, iceCap));
  return clamp((pt + 0.08) * settle * cities, 0.0, 1.0);
}

// -- Arid (archetype 1) ----------------------------------------------------------
// colSand the low plains, colRock the high ground, colForest dark basalt,
// colShallow the canyon floors, colSnow the polar frost

float aridCanyon(vec3 p) {
  return smoothstep(0.92, 0.99, pgRidge(p * 1.8 + 7.0, 6));
}

float aridHeight(vec3 p, out float cont) {
  cont = pgFbm(p * 1.4 * landScale, 6);
  return cont * 0.5 + pgRidge(p * 4.0, 9) * 0.4 * mountains - aridCanyon(p) * 0.25;
}

vec3 aridAlbedo(vec3 p, float lat, float cont) {
  vec3 alb = mix(colSand, colRock, smoothstep(-0.3, 0.4, cont));
  alb = mix(alb, colForest, smoothstep(0.0, 0.3, pgFbm(p * 2.2 + 4.0, 6)) * 0.85);
  alb = mix(alb, colShallow, aridCanyon(p));
  // wind streaks: dust dragged east-west
  alb *= 0.9 + 0.2 * (pgFbm(vec3(p.x * 3.0, p.y * 24.0, p.z * 3.0), 4) * 0.5 + 0.5);
  alb *= 0.85 + 0.3 * (pgFbm(p * 70.0, 4) * 0.5 + 0.5);
  return mix(alb, colSnow, pgIceCap(p, lat, iceCap));
}

// -- Cratered (archetype 2) ------------------------------------------------------
// colSand the highlands, colGrass patches of them, colRock the dark basins
// (maria), colForest a mineral mottle, colShallow the cracks of an icy one
// (`frozen`), colTundra fresh ejecta, colSnow polar ice

float crateredBasins(vec3 p) {
  return smoothstep(-0.05, 0.25, pgFbm(p * 1.2 * landScale + 3.0, 5) - seaLevel);
}

float crateredHeight(vec3 p, out float fresh) {
  float basins = crateredBasins(p);
  float h = pgFbm(p * 2.0, 6) * 0.15 * mountains + pgRidge(p * 5.0, 6) * 0.05 * mountains;
  h = h * mix(1.0, 0.4, basins) - basins * 0.05;
  return h + pgCraters(p, craters, fresh);
}

vec3 crateredAlbedo(vec3 p, float lat, float fresh) {
  float basins = crateredBasins(p);
  vec3 alb = mix(colSand, colGrass, smoothstep(-0.15, 0.3, pgFbm(p * 1.7 + 29.0, 5)) * stain);
  alb = mix(alb, colRock, basins);
  // The mineral lies thickest in the basins, and is flung about by impacts
  alb = mix(alb, colForest, smoothstep(-0.1, 0.35, pgFbm(p * 4.0 + 17.0, 5) + basins * 0.15) * stain);
  if (frozen > 0.0) {
    // Long cracks through the ice, stained by what wells up in them
    vec3 q = p + pgWarp(p * 1.3, 3) * 0.35;
    float wide = smoothstep(0.018, 0.005, abs(pgNoise(q * 2.3))) * smoothstep(-0.25, 0.1, pgNoise(q * 1.9 + 8.0));
    float fine = smoothstep(0.022, 0.007, abs(pgNoise(q * 6.1 + 3.0))) * smoothstep(-0.05, 0.25, pgNoise(q * 2.7 + 5.0));
    float crack = max(wide, fine * 0.7);
    alb = mix(alb, colShallow, crack * 0.75 * frozen);
  }
  alb *= 0.8 + 0.4 * (pgFbm(p * 50.0, 4) * 0.5 + 0.5);
  alb = mix(alb, colTundra, clamp(fresh, 0.0, 1.0) * 0.6);
  return mix(alb, colSnow, pgIceCap(p, lat, iceCap));
}

// -- Lava (archetype 3) ----------------------------------------------------------
// colForest the dark crust, colRock the lighter crust, colShallow the cooling
// rims of the channels

float lavaRidge(vec3 p) {
  return pgRidge(p * 3.2 * landScale + pgWarp(p * 2.0, 4) * 0.8, 8);
}

float lavaMelt(vec3 p, float r) {
  return smoothstep(1.0 - 0.45 * melt, 1.0 - 0.15 * melt, r) * smoothstep(-0.1, 0.3, pgFbm(p * 1.5 + 9.0, 4) + melt * 0.3);
}

// -- Giant (archetype 4) ---------------------------------------------------------
// colSand, colRock, colForest, colGrass the bands, colShallow the storms,
// colTundra the poles

// A level for each band, with seeded steps between them
float giantLevel(float x, float salt) {
  float i = floor(x);
  float s = floor(seedOffset.x * 97.0);
  return mix(pgHash(vec3(i, salt, s)), pgHash(vec3(i + 1.0, salt, s)), smoothstep(0.25, 0.75, x - i));
}

// The bands at `n`: x the broad ones, y the narrow ones, [0, 1] both
vec2 giantBands(vec3 n) {
  // the storms wind the bands about them
  n = pgStormTurn(n, storm1, 2.5);
  n = pgStormTurn(n, storm2, 2.5);
  n = pgStormTurn(n, storm3, 2.5);
  vec3 p = n + seedOffset;
  vec3 w = pgWarp(vec3(p.x * 2.0, p.y * 6.0, p.z * 2.0), 4);
  float eddy = pgFbm(vec3(p.x * 4.0, p.y * 16.0, p.z * 4.0) + w * 2.5, 7);
  // the narrow curls along the bands' edges
  float curl = pgFbm(vec3(p.x * 11.0, p.y * 30.0, p.z * 11.0) + w * 5.0, 5);
  float b = n.y + (w.x * 0.05 + eddy * 0.06 + curl * 0.025) * turbulence;
  return vec2(giantLevel(b * bands, 1.0), giantLevel(b * bands * 3.1 + 40.0, 2.0) + (eddy + curl) * 0.35);
}

vec3 giantAlbedo(vec3 n) {
  vec2 v = giantBands(n);
  float x = v.x * 0.75 + v.y * 0.25;
  vec3 alb = mix(colSand, colRock, smoothstep(0.2, 0.5, x));
  alb = mix(alb, colForest, smoothstep(0.5, 0.75, x));
  alb = mix(alb, colGrass, smoothstep(0.65, 0.95, v.y) * 0.7);
  alb = mix(alb, colTundra, smoothstep(0.72, 0.97, abs(n.y) + (v.y - 0.5) * 0.08));
  float d = min(pgStormDist(n, storm1), min(pgStormDist(n, storm2), pgStormDist(n, storm3)));
  // a pale collar round each storm, then its own colour, banded as it winds
  alb = mix(alb, colGrass, smoothstep(1.5, 1.0, d) * 0.35);
  return mix(alb, colShallow * (0.75 + 0.5 * v.y), smoothstep(1.15, 0.55, d));
}

// -- All archetypes --------------------------------------------------------------

// Height (about [-0.6, 1]) at the unit direction `n`; `isSea` is 1 where it
// is a sea surface (no bumps)
float heightAt(vec3 n, out float isSea) {
  vec3 p = n + seedOffset;
  isSea = 0.0;
  if (archetype < 0.5) {
    float cont;
    float h = pgTerrain(p, landScale, seaLevel, mountains, cont);
    isSea = cont < 0.0 ? 1.0 : 0.0;
    float fr;
    return h + pgCraters(p, craters, fr);
  }
  if (archetype < 1.5) {
    float cont, fr;
    return aridHeight(p, cont) + pgCraters(p, craters, fr);
  }
  if (archetype < 2.5) {
    float fr;
    return crateredHeight(p, fr);
  }
  if (archetype > 3.5) return 0.0;
  float r = lavaRidge(p);
  return r * 0.3 - lavaMelt(p, r) * 0.2 + pgFbm(p * 6.0, 4) * 0.1;
}

// What glows of itself at `n` (city lights, molten rock), [0, 1]
float glowAt(vec3 n) {
  vec3 p = n + seedOffset;
  if (archetype < 0.5) {
    if (cities <= 0.0) return 0.0;
    float cont;
    float h = pgTerrain(p, landScale, seaLevel, mountains, cont);
    return terrestrialLights(p, n, abs(n.y), h, cont);
  }
  if (archetype < 2.5) return 0.0;
  if (archetype > 3.5) return melt > 0.0 ? melt * (0.35 + 0.65 * clamp(giantBands(n).x, 0.0, 1.0)) : 0.0;
  float r = lavaRidge(p);
  return clamp(lavaMelt(p, r) + smoothstep(0.75, 0.92, r) * 0.15, 0.0, 1.0);
}

// Albedo at `n`, `sea` 1 where water glints
vec3 albedoAt(vec3 n, out float sea) {
  vec3 p = n + seedOffset;
  float lat = abs(n.y);
  sea = 0.0;
  if (archetype < 0.5) {
    float cont;
    float h = pgTerrain(p, landScale, seaLevel, mountains, cont);
    return terrestrialAlbedo(p, lat, h, cont, sea);
  }
  if (archetype < 1.5) {
    float cont, fresh;
    aridHeight(p, cont);
    pgCraters(p, craters, fresh);
    return mix(aridAlbedo(p, lat, cont), colTundra, clamp(fresh, 0.0, 1.0) * 0.4);
  }
  if (archetype < 2.5) {
    float fresh;
    crateredHeight(p, fresh);
    return crateredAlbedo(p, lat, fresh);
  }
  if (archetype > 3.5) return giantAlbedo(n);
  float r = lavaRidge(p);
  float m = lavaMelt(p, r);
  vec3 alb = mix(colForest, colRock, pgFbm(p * 20.0, 5) * 0.5 + 0.5);
  alb = mix(alb, colShallow, smoothstep(0.7, 0.9, r) * 0.5);
  return mix(alb, colForest * 0.5, m);
}

float clouds(vec3 n) {
  vec3 a = n;
  // a few storms curl the field
  for (int i = 0; i < 3; i++) {
    vec3 c = normalize(vec3(pgHash(seedOffset + vec3(i, 1, 0)), pgHash(seedOffset + vec3(i, 2, 0)),
                            pgHash(seedOffset + vec3(i, 3, 0))) * 2.0 - 1.0);
    float k = (pgHash(seedOffset + vec3(i, 4, 0)) > 0.5 ? 1.0 : -1.0) * (2.2 + float(i) * 0.5);
    a = pgSwirl(a, c, k * sign(c.y + 1e-3), 0.12 + 0.05 * float(i));
  }
  vec3 q = a + seedOffset;
  vec3 w = pgWarp(q * 2.1, 4);
  float lat = abs(a.y);
  float belt = 0.55 + 0.35 * exp(-pow(lat / 0.12, 2.0)) + 0.35 * exp(-pow((lat - 0.62) / 0.15, 2.0))
             - 0.25 * exp(-pow((lat - 0.33) / 0.10, 2.0));
  float base = pgFbm(vec3(q.x, q.y * 1.6, q.z) * 3.0 + w * 1.4, 8);
  float detail = pgFbm(q * 28.0 + w * 3.0, 5) * 0.18;
  float cu = smoothstep(-0.02, 0.26, base + detail - (0.22 - belt * cloudCover * 0.45));
  // high streaky cirrus
  float ci = pgFbm(vec3(q.x * 2.5, q.y * 11.0, q.z * 2.5) + w * 2.5, 7);
  ci = smoothstep(0.18, 0.55, ci) * 0.45 * smoothstep(0.2, 0.6, lat + 0.2);
  return clamp((cu + ci * (1.0 - cu)) * min(cloudCover * 1.5, 1.0), 0.0, 1.0);
}

void main() {
  vec3 n = cubeMapDir(uv);

  if (pass > 1.5) {
    outColor = vec4(clouds(n), 0.0, 0.0, 1.0);
    return;
  }

  if (pass < 0.5) {
    float sea;
    vec3 alb = albedoAt(n, sea);
    outColor = vec4(sqrt(max(alb, vec3(0.0))), sea);
    return;
  }

  // The normal from the height a texel or so either way (a sea is flat)
  vec3 tx = normalize(cross(n, abs(n.y) < 0.99 ? vec3(0, 1, 0) : vec3(1, 0, 0)));
  vec3 ty = cross(n, tx);
  float e = 1.5 / genSize.x;
  float isSea, f1;
  float h = heightAt(n, isSea);
  float hx = heightAt(normalize(n + tx * e), f1);
  float hy = heightAt(normalize(n + ty * e), f1);
  vec3 N = normalize(n - (tx * (hx - h) + ty * (hy - h)) / e * relief * (1.0 - isSea));
  outColor = vec4(N * 0.5 + 0.5, sqrt(glowAt(n)));
}
