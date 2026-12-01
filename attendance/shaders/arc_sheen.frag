#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 u_center;
uniform float u_radius;
uniform float u_halfWidth;
uniform vec2 u_direction;
uniform vec4 u_color;

out vec4 fragColor;

void main() {
  vec2 delta = FlutterFragCoord().xy - u_center;
  float radius = length(delta);
  float direction = dot(delta / max(radius, 0.001), u_direction);
  float travel = smoothstep(0.79, 0.998, direction);
  float offset = abs(radius - u_radius) / u_halfWidth;
  float halo = 1.0 - smoothstep(0.0, 1.0, offset);
  float core = 1.0 - smoothstep(0.06, 0.33, offset);
  fragColor = u_color * travel * (0.55 * halo + 0.45 * core);
}
