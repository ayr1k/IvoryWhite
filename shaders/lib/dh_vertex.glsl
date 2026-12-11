
uniform mat4 gbufferModelViewInverse;

// Iris supplies dhMaterialId itself. Older Iris exposes it as an attribute.
flat out int lodMaterial;
out vec3 lodNormal;
out vec4 lodColor;
out vec2 lodLight;
out float lodViewDepth;

void main() {
    gl_Position = ftransform();
    lodViewDepth = -(gl_ModelViewMatrix * gl_Vertex).z;
    lodMaterial = dhMaterialId;
    lodNormal = normalize(mat3(gbufferModelViewInverse) * gl_NormalMatrix * gl_Normal);
    lodColor = gl_Color;
    lodLight = clamp(gl_MultiTexCoord2.xy / 240.0, 0.0, 1.0);
}
