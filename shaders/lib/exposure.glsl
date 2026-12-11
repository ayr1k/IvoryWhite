
#include "/lib/scene.glsl"
#include "/lib/water_column.glsl"
uniform int isEyeInWater;
uniform float frameTime;
uniform int frameCounter;
uniform vec3 previousCameraPosition;

/* RENDERTARGETS: 9 */
layout(location = 0) out vec4 outExposure;

void main() {
    vec4 history = texelFetch(colortex9, ivec2(0), 0);
    vec3 movement = cameraPosition - previousCameraPosition;
    bool restart = frameCounter <= 1 || dot(movement, movement) > 64.0;
    float targetImmersion = isEyeInWater == 1 ? 1.0 : 0.0;
    float immersed = restart ? targetImmersion : advanceImmersion(history.a, targetImmersion, frameTime);
    float measured = targetImmersion > 0.0 ? waterColumnLevel(vec3(0.0)) : UNKNOWN_WATER_LEVEL;
    if (gl_FragCoord.x >= 1.0) {
        vec4 previousMedium = texelFetch(colortex9, ivec2(1, 0), 0);
        float sky = smoothstep(0.01, 0.66, float(eyeBrightness.y) / 240.0);
        float response = 1.0 - exp(-2.8 * clamp(frameTime, 0.0, 0.10));
        outExposure = vec4(restart ? sky : mix(previousMedium.r, sky, response), measured, 0.0, 0.0);
        return;
    }

    float next = 1.0;
#ifdef AUTO_EXPOSURE
    float skyAccess = smoothstep(0.20, 1.0, float(eyeBrightnessSmooth.y) / 240.0);
    float dayExposure = mix(1.19, 0.90 + 0.09 * rainStrength, skyAccess);
    // Exposure follows the light at the eye, independently of screen contents.
    float target = mix(mix(1.22, dayExposure, daylight()), mix(1.15, 0.97, daylight()), smoothstep(0.0, 1.0, immersed));
    float old = history.r;
    float speed = target > old ? 0.70 : 1.45;
    float blend = 1.0 - exp(-clamp(frameTime, 0.0, 0.10) * speed);
    next = old <= 0.0 || restart ? target : mix(old, target, blend);
#endif
    // Keep wet ground across the rain-to-clear transition. The incoming rain
    // fades independently of the previously accumulated surface water.
    float rain = sqrt(saturate(rainStrength));
    float previousRain = frameCounter <= 1 ? rain : saturate(history.y);
    float speedOfChange = rain > previousRain ? 0.84 : 0.041;
    float moisture = mix(previousRain, rain, 1.0 - exp(-clamp(frameTime, 0.0, 0.10) * speedOfChange));
    float waterDepth = 0.0;
    if (immersed > 0.003) {
        float previousDepth = max(0.0, history.b - movement.y);
        float level = targetImmersion > 0.0 ? measured : previousDepth;
        waterDepth = advanceWaterDepth(level, previousDepth, float(eyeBrightnessSmooth.y) / 240.0,
                                      frameTime, restart);
    }
    outExposure = vec4(next, moisture, waterDepth, immersed);
}
