// SPDX-License-Identifier: GPL-2.0-only

import java.nio.file.Files;
import java.nio.file.Path;
import net.minecraft.SharedConstants;
import net.minecraft.core.BlockPos;
import net.minecraft.server.Bootstrap;
import net.minecraft.world.level.EmptyBlockGetter;
import net.minecraft.world.level.block.Block;

public final class ShapeAudit {
    public static void main(String[] args) throws Exception {
        if (args.length != 1) throw new IllegalArgumentException("Usage: ShapeAudit <output.tsv>");
        SharedConstants.tryDetectVersion();
        Bootstrap.bootStrap();
        write(Path.of(args[0]));
    }

    private static void write(Path output) throws java.io.IOException {
        int count = 0;
        try (var writer = Files.newBufferedWriter(output)) {
            for (var state : Block.BLOCK_STATE_REGISTRY) {
                var shape = state.getShape(EmptyBlockGetter.INSTANCE, BlockPos.ZERO);
                writer.write(state.toString() + "\t" + state.getRenderShape() + "\t" + state.getLightEmission() + "\t");
                if (Block.isShapeFullBlock(shape)) writer.write("full");
                else {
                    for (var box : shape.toAabbs()) {
                        double[] bounds = {box.minX, box.minY, box.minZ, box.maxX, box.maxY, box.maxZ};
                        for (double bound : bounds) writer.write(Math.round(bound * 256) + ",");
                        writer.write(";");
                    }
                }
                writer.newLine();
                ++count;
            }
        }
        System.out.println("IVORY SHAPE AUDIT " + count + " block states");
    }
}
