#ifndef IVORY_SHAPE_MATERIALS
#define IVORY_SHAPE_MATERIALS

const int FIRST_SHAPED_BLOCK = 12000;
const int AFTER_SHAPED_BLOCK = 12652;
const int FIRST_NO_VOXEL_BLOCK = 11040;
const int AFTER_NO_VOXEL_BLOCK = 11066;

int voxelShapeId(int blockId) {
    return blockId >= FIRST_SHAPED_BLOCK && blockId < AFTER_SHAPED_BLOCK
        ? blockId - FIRST_SHAPED_BLOCK + 1 : 0;
}

int shapedMaterial(int blockId) {
    if (blockId >= 12636) return 27;
    if (blockId >= 12634) return 19;
    if (blockId >= 12632) return 18;
    if (blockId >= 12617) return 13;
    if (blockId >= 12612) return 11;
    if (blockId >= 12611) return 9;
    if (blockId >= 12602) return 7;
    if (blockId >= 12592) return 6;
    if (blockId >= 12576) return 4;
    return 0;
}

#endif
