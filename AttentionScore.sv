`timescale 1ns/1ps

module Attention_Scores (
    input wire clk,
    input wire reset,
    input wire start,

    input wire signed [7:0] Q8 [0:3][0:3],
    input wire signed [7:0] K8 [0:3][0:3],

    output wire signed [31:0] S32 [0:3][0:3],
    output wire done
);

    logic signed [7:0] q8_reg [0:3][0:3];
    logic signed [7:0] k8_reg [0:3][0:3];
    logic multiplier_start;
    logic in_flight;

    wire signed [7:0] KT [0:3][0:3];

    always_ff @(posedge clk) begin
        if (reset) begin
            multiplier_start <= 1'b0;
            in_flight        <= 1'b0;

            for (int row = 0; row < 4; row++) begin
                for (int col = 0; col < 4; col++) begin
                    q8_reg[row][col] <= 8'sd0;
                    k8_reg[row][col] <= 8'sd0;
                end
            end
        end else begin
            multiplier_start <= 1'b0;

            if (start && (!in_flight || done)) begin
                for (int row = 0; row < 4; row++) begin
                    for (int col = 0; col < 4; col++) begin
                        q8_reg[row][col] <= Q8[row][col];
                        k8_reg[row][col] <= K8[row][col];
                    end
                end

                // The multiplier samples this pulse on the next clock edge.
                multiplier_start <= 1'b1;
                in_flight        <= 1'b1;
            end else if (done) begin
                in_flight <= 1'b0;
            end
        end
    end

    // Transpose the registered K matrix.
    generate
        for (genvar row = 0; row < 4; row++) begin : g_row
            for (genvar col = 0; col < 4; col++) begin : g_col
                assign KT[row][col] = k8_reg[col][row];
            end
        end
    endgenerate

    Matrix_Mult_4x4 u_attention_multiplier (
        .clk  (clk),
        .reset(reset),
        .start(multiplier_start),

        // Matrix A = registered Q.
        .A00(q8_reg[0][0]), .A01(q8_reg[0][1]),
        .A02(q8_reg[0][2]), .A03(q8_reg[0][3]),

        .A10(q8_reg[1][0]), .A11(q8_reg[1][1]),
        .A12(q8_reg[1][2]), .A13(q8_reg[1][3]),

        .A20(q8_reg[2][0]), .A21(q8_reg[2][1]),
        .A22(q8_reg[2][2]), .A23(q8_reg[2][3]),

        .A30(q8_reg[3][0]), .A31(q8_reg[3][1]),
        .A32(q8_reg[3][2]), .A33(q8_reg[3][3]),

        // Matrix B = transpose of registered K.
        .B00(KT[0][0]), .B01(KT[0][1]),
        .B02(KT[0][2]), .B03(KT[0][3]),

        .B10(KT[1][0]), .B11(KT[1][1]),
        .B12(KT[1][2]), .B13(KT[1][3]),

        .B20(KT[2][0]), .B21(KT[2][1]),
        .B22(KT[2][2]), .B23(KT[2][3]),

        .B30(KT[3][0]), .B31(KT[3][1]),
        .B32(KT[3][2]), .B33(KT[3][3]),

        // Matrix C = raw attention scores.
        .C00(S32[0][0]), .C01(S32[0][1]),
        .C02(S32[0][2]), .C03(S32[0][3]),

        .C10(S32[1][0]), .C11(S32[1][1]),
        .C12(S32[1][2]), .C13(S32[1][3]),

        .C20(S32[2][0]), .C21(S32[2][1]),
        .C22(S32[2][2]), .C23(S32[2][3]),

        .C30(S32[3][0]), .C31(S32[3][1]),
        .C32(S32[3][2]), .C33(S32[3][3]),

        .done(done)
    );

endmodule