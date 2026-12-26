#ifndef include_sky_object
#define include_sky_object

/* One thing in the sky (Render/Backdrop.lua, SkyEvents.lua): a pulsar, a
   supernova, a comet... Shared by its vertex and fragment shader. */

#group 2
layout(std140) uniform SkyObject {
  vec4 skyDir;   // xyz: the way to it, w: which kind (SkyEvents.KIND)
  vec4 skyAlong; // xyz: across the sky, square to skyDir: which way its long side lies, w: half its length (radians)
  vec4 skyColor; // rgb: its light, w: half its width (radians)
  vec4 skyTime;  // x: seconds it has been there, y: 0..1 through its time, z: how bright (0..1), w: its own number
};

#endif
