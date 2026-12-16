#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uStrength;
uniform float uLightX;
uniform float uLightY;

out vec4 fragColor;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float paperHeight(vec2 p) {
  float h1 = sin((p.x + p.y) * 0.34) * cos((p.x - p.y) * 0.34);
  float h2 = 0.5 * sin(p.x * 0.52 + cos(p.y * 0.48));
  float grain = (hash21(floor(p * 0.85)) - 0.5) * 0.65;
  return h1 + h2 + grain;
}

void main() {
  vec2 uv = FlutterFragCoord().xy;
  float h = paperHeight(uv);
  float hx = paperHeight(uv + vec2(1.0, 0.0));
  float hy = paperHeight(uv + vec2(0.0, 1.0));

  vec3 n = normalize(vec3((h - hx) * 1.4, (h - hy) * 1.4, 1.0));
  vec3 l = normalize(vec3(uLightX, uLightY, 0.85));
  vec3 v = vec3(0.0, 0.0, 1.0);
  vec3 halfVec = normalize(l + v);

  float diff = clamp(dot(n, l), 0.0, 1.0);
  float spec = pow(clamp(dot(n, halfVec), 0.0, 1.0), 18.0);

  float hi = clamp((diff - 0.52) * 0.36 + spec * 0.28, 0.0, 0.35) * uStrength;
  float lo = clamp((0.52 - diff) * 0.32, 0.0, 0.28) * uStrength;

  // Premultiplied alpha: warm highlight vs deep cotton shadow
  vec3 col = vec3(1.0, 0.98, 0.94) * hi + vec3(0.16, 0.12, 0.08) * lo;
  float alpha = clamp(hi + lo, 0.0, 0.45);
  fragColor = vec4(col, alpha);
}
