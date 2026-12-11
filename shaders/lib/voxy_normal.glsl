
vec3 voxyFaceNormal(uint face) {
    uint axis = face >> 1u;
    float signOfFace = (face & 1u) == 1u ? 1.0 : -1.0;
    return vec3(axis == 2u, axis == 0u, axis == 1u) * signOfFace;
}
