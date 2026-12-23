#version 460 core

#include <flutter/runtime_effect.glsl>

// Impeller ImageFilter.shader binds uSize (float indices 0, 1) and uTexture
// (sampler 0) automatically. Custom float uniforms begin at index 2.
uniform vec2 uSize;        // 0, 1
uniform float uRadius;     // 2
uniform float uRefraction; // 3
uniform float uChromatic;  // 4
uniform float uVibrancy;   // 5
uniform float uDarkMode;   // 6
uniform vec4 uTint;        // 7, 8, 9, 10
uniform sampler2D uTexture;

out vec4 fragColor;

float sdRoundedBox(vec2 p, vec2 halfSize, float radius) {
  vec2 q = abs(p) - halfSize + vec2(radius);
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - radius;
}

vec2 toSamplerUV(vec2 uv) {
  vec2 clamped = clamp(uv, vec2(0.002), vec2(0.998));
#ifdef IMPELLER_TARGET_OPENGLES
  clamped.y = 1.0 - clamped.y;
#endif
  return clamped;
}

void main() {
  vec2 safeSize = max(uSize, vec2(1.0));
  vec2 fragPx = FlutterFragCoord().xy;
  vec2 uv = fragPx / safeSize;

  vec2 halfSize = safeSize * 0.5;
  vec2 p = fragPx - halfSize;
  float minHalf = min(halfSize.x, halfSize.y);
  float radius = clamp(uRadius, 1.0, minHalf);

  float d = sdRoundedBox(p, halfSize, radius);
  float edgeDist = max(-d, 0.0);

  // Curved glass bevel zone along the rounded perimeter.
  float bevel = clamp(minHalf * 0.42, 6.0, 26.0);
  float rimFactor = 1.0 - smoothstep(0.0, bevel, edgeDist);
  float rimCurve = rimFactor * rimFactor;

  // Outward surface normal via symmetric SDF gradient.
  const float eps = 1.0;
  vec2 grad = vec2(
    sdRoundedBox(p + vec2(eps, 0.0), halfSize, radius) -
        sdRoundedBox(p - vec2(eps, 0.0), halfSize, radius),
    sdRoundedBox(p + vec2(0.0, eps), halfSize, radius) -
        sdRoundedBox(p - vec2(0.0, eps), halfSize, radius)
  );
  vec2 normal = normalize(grad + vec2(1e-5, 0.0));

  // Optical lensing displacement + subtle RGB chromatic dispersion at the bevel.
  vec2 refractOffset = -normal * rimCurve * uRefraction * (bevel / safeSize);
  vec2 chromaOffset = normal * rimCurve * uChromatic;

  vec2 baseUV = uv + refractOffset;
  float r = texture(uTexture, toSamplerUV(baseUV + chromaOffset)).r;
  float g = texture(uTexture, toSamplerUV(baseUV)).g;
  float b = texture(uTexture, toSamplerUV(baseUV - chromaOffset)).b;
  vec3 rgb = vec3(r, g, b);

  // Subtle vibrancy boost mimics Apple's optical backdrop saturation.
  float luma = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
  rgb = mix(vec3(luma), rgb, uVibrancy);

  // Apply adaptive glass tint.
  rgb = mix(rgb, uTint.rgb, clamp(uTint.a, 0.0, 1.0));

  // Directional Fresnel specular highlight (top-left primary + bottom-right rim).
  vec2 lightDir = normalize(vec2(-0.62, -0.78));
  float keyLight = max(dot(normal, lightDir), 0.0);
  float bounceLight = max(dot(normal, -lightDir), 0.0) * 0.35;
  float specularRim = 1.0 - smoothstep(0.0, 2.2, edgeDist);
  float innerGlow =
      (1.0 - smoothstep(0.0, bevel * 0.75, edgeDist)) * (0.12 + 0.24 * keyLight);

  vec3 highlightColor = mix(vec3(1.0), vec3(0.92, 0.96, 1.0), uDarkMode);
  float rimIntensity = mix(0.50, 0.30, uDarkMode);
  float glowIntensity = mix(0.24, 0.12, uDarkMode);

  rgb += highlightColor * (
    specularRim * (0.24 + 0.56 * keyLight + bounceLight) * rimIntensity +
    innerGlow * glowIntensity
  );

  // Premultiplied opaque output inside the clipped glass silhouette.
  fragColor = vec4(clamp(rgb, 0.0, 1.0), 1.0);
}
