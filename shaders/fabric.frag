#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec3 uColor;
out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy;
  float weave = 0.06 * sin(p.x * 1.6) * sin(p.y * 1.6);
  float light = 1.15 - 0.45 * (p.y / uSize.y);
  fragColor = vec4(clamp(uColor * light + weave, 0.0, 1.0), 1.0);
}


