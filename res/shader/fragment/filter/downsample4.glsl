#version 330

#group 3
uniform sampler2D src;
in vec2 uv;
out vec4 outColor;

/* A quarter-size copy: each texel the mean of the 4x4 source texels under it,
   in four bilinear taps (each the mean of a 2x2 block). */
void main() {
    vec2 t = 1.0 / vec2(textureSize(src, 0));
    outColor = 0.25 * (texture(src, uv + vec2(-t.x, -t.y))
                     + texture(src, uv + vec2( t.x, -t.y))
                     + texture(src, uv + vec2(-t.x,  t.y))
                     + texture(src, uv + vec2( t.x,  t.y)));
}
