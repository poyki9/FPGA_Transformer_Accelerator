`timescale 1ns/1ps

module Transformer_Block_Top #(
    parameter int unsigned SHIFT = 4
) (
    input wire clk,
    input wire reset,
    input wire start,

    // Attention input and projection weights.
    input wire signed [7:0] X   [0:3][0:3],
    input wire signed [7:0] WQ  [0:3][0:3],
    input wire signed [7:0] WK  [0:3][0:3],
    input wire signed [7:0] WV  [0:3][0:3],
    input wire signed [7:0] WO8 [0:3][0:3],

    // First LayerNorm parameters.
    input wire signed [7:0] gamma1 [0:3],
    input wire signed [7:0] beta1  [0:3],

    // Feed-forward weights and biases.
    input wire signed [7:0] W1 [0:3][0:3],
    input wire signed [7:0] W2 [0:3][0:3],
    input wire signed [7:0] b1 [0:3],
    input wire signed [7:0] b2 [0:3],

    // Second LayerNorm parameters.
    input wire signed [7:0] gamma2 [0:3],
    input wire signed [7:0] beta2  [0:3],

    output wire signed [7:0] Z8 [0:3][0:3],
    output wire busy,
    output wire done
);

    // Four bits are needed for the nine controller states.
    typedef enum logic [3:0] {
        IDLE,
        START_ATTENTION_NORM,
        WAIT_ATTENTION_NORM,
        START_FFN,
        WAIT_FFN,
        START_NORM2,
        WAIT_NORM2,
        STORE_OUTPUT,
        DONE
    } state_t;

    state_t state;

    // Capture every input that belongs to the accepted request.
    logic signed [7:0] x_reg  [0:3][0:3];
    logic signed [7:0] wq_reg [0:3][0:3];
    logic signed [7:0] wk_reg [0:3][0:3];
    logic signed [7:0] wv_reg [0:3][0:3];
    logic signed [7:0] wo_reg [0:3][0:3];
    logic signed [7:0] w1_reg [0:3][0:3];
    logic signed [7:0] w2_reg [0:3][0:3];

    logic signed [7:0] gamma1_reg [0:3];
    logic signed [7:0] beta1_reg  [0:3];
    logic signed [7:0] gamma2_reg [0:3];
    logic signed [7:0] beta2_reg  [0:3];
    logic signed [7:0] b1_reg     [0:3];
    logic signed [7:0] b2_reg     [0:3];

    wire signed [7:0] N8          [0:3][0:3];
    wire signed [7:0] F8          [0:3][0:3];
    wire signed [7:0] R2_8        [0:3][0:3];
    wire signed [7:0] norm2_out   [0:3][0:3];
    logic signed [7:0] output_reg [0:3][0:3];

    wire attention_norm_start;
    wire attention_norm_done;
    wire ffn_start;
    wire ffn_done;
    wire norm2_start;
    wire norm2_done;

    assign attention_norm_start = (state == START_ATTENTION_NORM);
    assign ffn_start            = (state == START_FFN);
    assign norm2_start          = (state == START_NORM2);

    assign busy = (state != IDLE);
    assign done = (state == DONE);

    Attention_Norm_Top #(
        .SHIFT(SHIFT)
    ) u_attention_norm (
        .clk   (clk),
        .reset (reset),
        .start (attention_norm_start),

        .X     (x_reg),
        .WQ    (wq_reg),
        .WK    (wk_reg),
        .WV    (wv_reg),
        .WO8   (wo_reg),
        .gamma (gamma1_reg),
        .beta  (beta1_reg),

        .N8   (N8),
        .busy (),
        .done (attention_norm_done)
    );

    Feed_Forward_4x4 #(
        .SHIFT(SHIFT)
    ) u_ffn (
        .clk   (clk),
        .reset (reset),
        .start (ffn_start),

        .N8 (N8),
        .W1 (w1_reg),
        .W2 (w2_reg),
        .b1 (b1_reg),
        .b2 (b2_reg),

        .F8   (F8),
        .busy (),
        .done (ffn_done)
    );

    // The second skip connection uses the input to the FFN.
    // This module is combinational and needs no start/done signals.
    Residual_Add_4x4 u_residual2 (
        .X8 (N8),
        .Y8 (F8),
        .R8 (R2_8)
    );

    LayerNorm_Matrix_4x4 u_norm2 (
        .clk   (clk),
        .reset (reset),
        .start (norm2_start),

        .R8    (R2_8),
        .gamma (gamma2_reg),
        .beta  (beta2_reg),

        .N8   (norm2_out),
        .busy (),
        .done (norm2_done)
    );

    generate
        for (genvar r = 0; r < 4; r++) begin : g_rows
            for (genvar c = 0; c < 4; c++) begin : g_cols
                assign Z8[r][c] = output_reg[r][c];
            end
        end
    endgenerate

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;

            for (int r = 0; r < 4; r++) begin
                for (int c = 0; c < 4; c++) begin
                    x_reg[r][c]      <= 8'sd0;
                    wq_reg[r][c]     <= 8'sd0;
                    wk_reg[r][c]     <= 8'sd0;
                    wv_reg[r][c]     <= 8'sd0;
                    wo_reg[r][c]     <= 8'sd0;
                    w1_reg[r][c]     <= 8'sd0;
                    w2_reg[r][c]     <= 8'sd0;
                    output_reg[r][c] <= 8'sd0;
                end
            end

            for (int c = 0; c < 4; c++) begin
                gamma1_reg[c] <= 8'sd0;
                beta1_reg[c]  <= 8'sd0;
                gamma2_reg[c] <= 8'sd0;
                beta2_reg[c]  <= 8'sd0;
                b1_reg[c]     <= 8'sd0;
                b2_reg[c]     <= 8'sd0;
            end
        end else begin
            case (state)
                IDLE: begin
                    if (start) begin
                        for (int r = 0; r < 4; r++) begin
                            for (int c = 0; c < 4; c++) begin
                                x_reg[r][c]  <= X[r][c];
                                wq_reg[r][c] <= WQ[r][c];
                                wk_reg[r][c] <= WK[r][c];
                                wv_reg[r][c] <= WV[r][c];
                                wo_reg[r][c] <= WO8[r][c];
                                w1_reg[r][c] <= W1[r][c];
                                w2_reg[r][c] <= W2[r][c];
                            end
                        end

                        for (int c = 0; c < 4; c++) begin
                            gamma1_reg[c] <= gamma1[c];
                            beta1_reg[c]  <= beta1[c];
                            gamma2_reg[c] <= gamma2[c];
                            beta2_reg[c]  <= beta2[c];
                            b1_reg[c]     <= b1[c];
                            b2_reg[c]     <= b2[c];
                        end

                        state <= START_ATTENTION_NORM;
                    end
                end

                START_ATTENTION_NORM: begin
                    state <= WAIT_ATTENTION_NORM;
                end

                WAIT_ATTENTION_NORM: begin
                    if (attention_norm_done)
                        state <= START_FFN;
                end

                START_FFN: begin
                    state <= WAIT_FFN;
                end

                WAIT_FFN: begin
                    if (ffn_done)
                        state <= START_NORM2;
                end

                START_NORM2: begin
                    state <= WAIT_NORM2;
                end

                WAIT_NORM2: begin
                    if (norm2_done)
                        state <= STORE_OUTPUT;
                end

                STORE_OUTPUT: begin
                    for (int r = 0; r < 4; r++) begin
                        for (int c = 0; c < 4; c++) begin
                            output_reg[r][c] <= norm2_out[r][c];
                        end
                    end

                    state <= DONE;
                end

                DONE: begin
                    state <= IDLE;
                end

                default: begin
                    state <= IDLE;
                end
            endcase
        end
    end

endmodule