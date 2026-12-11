
#include "/lib/math.glsl"
#include "/lib/materials.glsl"

uniform mat4 gbufferModelViewInverse;


#ifdef IV_TERRAIN
#include "/lib/wind.glsl"
uniform mat4 gbufferModelView;
in vec2 mc_Entity;
in vec4 at_midBlock;
#endif

#if defined(IV_TERRAIN) && defined(IV_SOLID)
in vec2 mc_midTexCoord;
flat out vec2 vertexSpriteCenter;
flat out vec2 vertexSpriteRadius;
out vec2 vertexWindOffset;
#ifdef VOLUMETRIC_FOLIAGE
flat out vec3 vertexLeafCell;
#endif
#endif

out vec2 vertexUV;
out vec2 vertexLight;
out vec4 vertexColor;
out vec3 vertexNormal;
out vec3 vertexPosition;
out float vertexViewDepth;
flat out int vertexMaterial;
flat out float vertexEmission;

void main() {
    vec4 view = gl_ModelViewMatrix * gl_Vertex;
    gl_Position = gl_ProjectionMatrix * view;
    vertexViewDepth = -view.z;
    vertexUV = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    vertexLight = clamp(gl_MultiTexCoord1.xy / 240.0, 0.0, 1.0);
    vertexColor = gl_Color;
    vertexNormal = normalOrUp(mat3(gbufferModelViewInverse) * gl_NormalMatrix * gl_Normal);
    vertexPosition = (gbufferModelViewInverse * view).xyz;
    vertexMaterial = MAT_DEFAULT;
    vertexEmission = 0.0;
#ifdef IV_TERRAIN
    int blockId = int(mc_Entity.x);
    vertexMaterial = materialId(blockId);
    vertexEmission = saturate(at_midBlock.w / 15.0);
    vec3 displacement = windOffset(vertexPosition, vertexMaterial, blockId, at_midBlock.xyz / 64.0);
#ifdef IV_SOLID
    vertexWindOffset = displacement.xz;
    vertexSpriteCenter = (gl_TextureMatrix[0] * vec4(mc_midTexCoord, 0.0, 1.0)).xy;
    vertexSpriteRadius = abs(vertexUV - vertexSpriteCenter);
#ifdef VOLUMETRIC_FOLIAGE
    vertexLeafCell = floor(vertexPosition + at_midBlock.xyz / 64.0 + cameraPosition);
#endif
#endif
    vertexPosition += displacement;
    gl_Position += gl_ProjectionMatrix * (gbufferModelView * vec4(displacement, 0.0));
#endif
}
