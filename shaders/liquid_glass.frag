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
uniform float uMagnify;    // 11
uniform sampler2D uTexture;

out vec4 fragColor;

float sdRoundedBox(vec2 p, vec2 halfSize, float radius) {
  vec2 q = abs(p) - halfSize + vec2(radius);
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - radius;
}

vec2 toSamplerUV(vec2 uv) {
  vec2 clamped = clamp(uv, vec2(0.0015), vec2(0.9985));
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

  // Broad curved meniscus bevel proportional to physical capsule height so
  // optical lensing visibly wraps backdrop detail around the rim.
  float bevel = clamp(minHalf * 0.60, 10.0, minHalf * 0.86);
  float t = clamp(edgeDist / max(bevel, 1.0), 0.0, 1.0);
  float oneMinusT = 1.0 - t;
  float rimSlope = oneMinusT * oneMinusT * (1.0 + 0.65 * oneMinusT);

  // Outward surface normal via symmetric SDF gradient.
  const float eps = 1.25;
  vec2 grad = vec2(
    sdRoundedBox(p + vec2(eps, 0.0), halfSize, radius) -
        sdRoundedBox(p - vec2(eps, 0.0), halfSize, radius),
    sdRoundedBox(p + vec2(0.0, eps), halfSize, radius) -
        sdRoundedBox(p - vec2(0.0, eps), halfSize, radius)
  );
  vec2 normal = normalize(grad + vec2(1e-5, 0.0));

  // 1) Convex interior lens magnification (strongest in lifted lens droplets).
  vec2 centered = uv - vec2(0.5);
  float interiorMask = smoothstep(0.0, bevel * 0.65, edgeDist);
  vec2 magnifyOffset = -centered * uMagnify * interiorMask;

  // 2) Snell's-law perimeter refraction bending background rays inward.
  vec2 refractOffset = -normal * rimSlope * uRefraction * (bevel / safeSize);

  // 3) Subtle prismatic RGB dispersion along the curved bevel rim.
  vec2 chromaOffset = normal * rimSlope * uChromatic;

  vec2 sampleUV = uv + magnifyOffset + refractOffset;
  float r = texture(uTexture, toSamplerUV(sampleUV + chromaOffset)).r;
  float g = texture(uTexture, toSamplerUV(sampleUV)).g;
  float b = texture(uTexture, toSamplerUV(sampleUV - chromaOffset)).b;
  vec3 rgb = vec3(r, g, b);

  // Luminous optical vibrancy preserves vivid thumbnail colors through glass.
  float luma = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
  rgb = mix(vec3(luma), rgb, uVibrancy);

  // Keep Light Mode crystal bright (never grey); apply subtle internal edge
  // depth strictly in Dark Mode.
  float edgeTrough =
      smoothstep(0.0, 2.5, edgeDist) * (1.0 - smoothstep(2.5, bevel * 0.40, edgeDist));
  rgb *= mix(1.0, 0.94, edgeTrough * uDarkMode);
  rgb = mix(rgb, vec3(1.0), (1.0 - uDarkMode) * 0.10);

  // Ultra-sheer glass tint.
  rgb = mix(rgb, uTint.rgb, clamp(uTint.a, 0.0, 0.25));

  // Directional Fresnel specular reflections: crisp pure-white top-left rim +
  // opposing cool bounce rim + delicate top caustic sheen.
  vec2 lightDir = normalize(vec2(-0.55, -0.84));
  float keyLight = max(dot(normal, lightDir), 0.0);
  float bounceLight = max(dot(normal, -lightDir), 0.0) * 0.48;
  float razorRim = 1.0 - smoothstep(0.0, 2.4, edgeDist);
  float causticBand =
      (1.0 - smoothstep(0.0, bevel * 0.55, edgeDist)) * (0.12 + 0.38 * keyLight);

  vec3 highlightColor = mix(vec3(1.0), vec3(0.95, 0.98, 1.0), uDarkMode);
  float rimIntensity = mix(0.85, 0.52, uDarkMode);
  float causticIntensity = mix(0.32, 0.16, uDarkMode);

  rgb += highlightColor * (
    razorRim * (0.35 + 0.65 * keyLight + bounceLight) * rimIntensity +
    causticBand * causticIntensity
  );

  fragColor = vec4(clamp(rgb, 0.0, 1.0), 1.0);
}
