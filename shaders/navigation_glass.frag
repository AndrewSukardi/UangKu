#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform sampler2D uBackdrop;
out vec4 fragColor;

void main() {
  vec2 point = FlutterFragCoord().xy;
  vec2 halfSize = 0.5 * uSize;
  vec2 p = point - halfSize;

  // Distance and normal to the curved rim of the capsule.
  float radius = min(halfSize.x, halfSize.y);
  float straight = halfSize.x - radius;
  vec2 radial = p - vec2(clamp(p.x, -straight, straight), 0.0);
  float distanceToEdge = radius - length(radial);
  vec2 normal = radial / max(length(radial), 0.001);

  // A 2% magnification and a narrow refracting rim. Keep the displacement
  // proportional to the short axis so wide controls never stretch the scene.
  float bevel = 1.0 - smoothstep(0.0, 0.38 * radius, distanceToEdge);
  vec2 source = halfSize + p / 1.02 - normal * (0.085 * radius * bevel);
  vec2 uv = source / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  fragColor = texture(uBackdrop, uv);
}
