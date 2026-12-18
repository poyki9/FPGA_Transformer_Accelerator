`timescale 1ns/1ps

module QKV_Requantization #(
    parameter int unsigned SHIFT = 4
) (
    input wire clk,
    input wire reset,
    input wire start,

    input wire signed [7:0] X [0:3][0:3],
    input wire signed [7:0] WQ [0:3][0:3],
    input wire signed [7:0] WK [0:3][0:3],
    input wire signed [7:0] WV [0:3][0:3],

    output wire signed [7:0] Q8 [0:3][0:3],
    output wire signed [7:0] K8 [0:3][0:3],
    output wire signed [7:0] V8 [0:3][0:3],

    output wire done
);

    wire signed [31:0] Q32 [0:3][0:3];
    wire signed [31:0] K32 [0:3][0:3];
    wire signed [31:0] V32 [0:3][0:3];

    wire qkv_done;

    QKV_Projection_4x4 u_qkv_projection (
    .clk  (clk),
    .reset(reset),
    .start(start),

    // Input matrix X.
    .X00(X[0][0]), .X01(X[0][1]),
    .X02(X[0][2]), .X03(X[0][3]),

    .X10(X[1][0]), .X11(X[1][1]),
    .X12(X[1][2]), .X13(X[1][3]),

    .X20(X[2][0]), .X21(X[2][1]),
    .X22(X[2][2]), .X23(X[2][3]),

    .X30(X[3][0]), .X31(X[3][1]),
    .X32(X[3][2]), .X33(X[3][3]),

    // Query weights.
    .WQ00(WQ[0][0]), .WQ01(WQ[0][1]),
    .WQ02(WQ[0][2]), .WQ03(WQ[0][3]),

    .WQ10(WQ[1][0]), .WQ11(WQ[1][1]),
    .WQ12(WQ[1][2]), .WQ13(WQ[1][3]),

    .WQ20(WQ[2][0]), .WQ21(WQ[2][1]),
    .WQ22(WQ[2][2]), .WQ23(WQ[2][3]),

    .WQ30(WQ[3][0]), .WQ31(WQ[3][1]),
    .WQ32(WQ[3][2]), .WQ33(WQ[3][3]),

    // Key weights.
    .WK00(WK[0][0]), .WK01(WK[0][1]),
    .WK02(WK[0][2]), .WK03(WK[0][3]),

    .WK10(WK[1][0]), .WK11(WK[1][1]),
    .WK12(WK[1][2]), .WK13(WK[1][3]),

    .WK20(WK[2][0]), .WK21(WK[2][1]),
    .WK22(WK[2][2]), .WK23(WK[2][3]),

    .WK30(WK[3][0]), .WK31(WK[3][1]),
    .WK32(WK[3][2]), .WK33(WK[3][3]),

    // Value weights.
    .WV00(WV[0][0]), .WV01(WV[0][1]),
    .WV02(WV[0][2]), .WV03(WV[0][3]),

    .WV10(WV[1][0]), .WV11(WV[1][1]),
    .WV12(WV[1][2]), .WV13(WV[1][3]),

    .WV20(WV[2][0]), .WV21(WV[2][1]),
    .WV22(WV[2][2]), .WV23(WV[2][3]),

    .WV30(WV[3][0]), .WV31(WV[3][1]),
    .WV32(WV[3][2]), .WV33(WV[3][3]),

    // Query results.
    .Q00(Q32[0][0]), .Q01(Q32[0][1]),
    .Q02(Q32[0][2]), .Q03(Q32[0][3]),

    .Q10(Q32[1][0]), .Q11(Q32[1][1]),
    .Q12(Q32[1][2]), .Q13(Q32[1][3]),

    .Q20(Q32[2][0]), .Q21(Q32[2][1]),
    .Q22(Q32[2][2]), .Q23(Q32[2][3]),

    .Q30(Q32[3][0]), .Q31(Q32[3][1]),
    .Q32(Q32[3][2]), .Q33(Q32[3][3]),

    // Key results.
    .K00(K32[0][0]), .K01(K32[0][1]),
    .K02(K32[0][2]), .K03(K32[0][3]),

    .K10(K32[1][0]), .K11(K32[1][1]),
    .K12(K32[1][2]), .K13(K32[1][3]),

    .K20(K32[2][0]), .K21(K32[2][1]),
    .K22(K32[2][2]), .K23(K32[2][3]),

    .K30(K32[3][0]), .K31(K32[3][1]),
    .K32(K32[3][2]), .K33(K32[3][3]),

    // Value results.
    .V00(V32[0][0]), .V01(V32[0][1]),
    .V02(V32[0][2]), .V03(V32[0][3]),

    .V10(V32[1][0]), .V11(V32[1][1]),
    .V12(V32[1][2]), .V13(V32[1][3]),

    .V20(V32[2][0]), .V21(V32[2][1]),
    .V22(V32[2][2]), .V23(V32[2][3]),

    .V30(V32[3][0]), .V31(V32[3][1]),
    .V32(V32[3][2]), .V33(V32[3][3]),

    .done(qkv_done)
);
    generate
        for (genvar row = 0; row < 4; row++) begin : g_row
            for(genvar col = 0; col < 4; col++) begin : g_col
                requantizer #(
                    .SHIFT(SHIFT)
                ) u_q (
                    .data_in (Q32[row][col]),
                    .data_out (Q8[row][col])
                );

                requantizer #(
                    .SHIFT(SHIFT)
                ) u_k (
                    .data_in (K32[row][col]),
                    .data_out(K8[row][col])
                );

                requantizer #(
                    .SHIFT(SHIFT)
                ) u_v (
                    .data_in (V32[row][col]),
                    .data_out(V8[row][col])
                );
            end
        end
    endgenerate

    assign done = qkv_done;

endmodule