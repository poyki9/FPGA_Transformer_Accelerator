`timescale 1ns/1ps

module Score_Scale_4x4 (
    input wire signed [31:0] scores [0:3][0:3],

    output wire signed [31:0] logits [0:3][0:3]
);

    generate
        for (genvar row = 0; row < 4; row++) begin : g_row
            for (genvar col = 0; col < 4; col ++) begin : g_col

                assign logits[row][col] = $signed(scores[row][col]) >>> 1;
            end
        end
    endgenerate
endmodule
