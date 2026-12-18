`timescale 1ns/1ps

module Attention_Norm_Top #(
    parameter int unsigned SHIFT = 4
) (
    input wire clk,
    input wire reset,
    input wire start,

    // Input embeddings and attention projection weights.
    input wire signed [7:0] X   [0:3][0:3],
    input wire signed [7:0] WQ  [0:3][0:3],
    input wire signed [7:0] WK  [0:3][0:3],
    input wire signed [7:0] WV  [0:3][0:3],
    input wire signed [7:0] WO8 [0:3][0:3],

    // LayerNorm parameters, shared across the four rows.
    input wire signed [7:0] gamma [0:3],
    input wire signed [7:0] beta  [0:3],

    // Normalized output matrix.
    output wire signed [7:0] N8 [0:3][0:3],

    output logic busy,
    output logic done
);

    logic signed [7:0] x_reg  [0:3][0:3];
    logic signed [7:0] wq_reg [0:3][0:3];
    logic signed [7:0] wk_reg [0:3][0:3];
    logic signed [7:0] wv_reg [0:3][0:3];
    logic signed [7:0] wo_reg [0:3][0:3];

    logic signed [7:0] gamma_reg [0:3];
    logic signed [7:0] beta_reg  [0:3];

    wire signed [7:0] residual_result [0:3][0:3];
    wire signed [7:0] norm_result     [0:3][0:3];

    logic signed [7:0] output_reg [0:3][0:3];

    logic attention_start;
    wire attention_busy;
    wire attention_done;

    logic norm_start;
    wire norm_busy;
    wire norm_done;

    Attention_Residual_Top #(
        .SHIFT(SHIFT)
    ) u_attention_residual (
        .clk   (clk),
        .reset (reset),
        .start (attention_start),

        .X   (x_reg),
        .WQ  (wq_reg),
        .WK  (wk_reg),
        .WV  (wv_reg),
        .WO8 (wo_reg),

        .R8 (residual_result),

        .busy (attention_busy),
        .done (attention_done)
    );

    LayerNorm_Matrix_4x4 u_layernorm (
        .clk   (clk),
        .reset (reset),
        .start (norm_start),

        .R8    (residual_result),
        .gamma (gamma_reg),
        .beta  (beta_reg),

        .N8 (norm_result),

        .busy (norm_busy),
        .done (norm_done)
    );

    generate
        for (genvar row = 0; row < 4; row++) begin : g_output_rows
            for (genvar col = 0; col < 4; col++) begin : g_output_cols
                assign N8[row][col] = output_reg[row][col];
            end
        end
    endgenerate

    typedef enum logic [2:0] {
        IDLE,
        START_ATTENTION,
        WAIT_ATTENTION,
        START_NORM,
        WAIT_NORM,
        STORE_OUTPUT,
        DONE
    } state_t;

    state_t state;

    always_comb begin
        attention_start = (state == START_ATTENTION);
        norm_start = (state == START_NORM);
        busy = (state != IDLE);
        done = (state == DONE);
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;

            for (int row = 0; row < 4; row++) begin
                for (int col = 0; col < 4; col ++) begin
                    x_reg[row][col]  <= 8'sd0;
                    wq_reg[row][col] <= 8'sd0;
                    wk_reg[row][col] <= 8'sd0;
                    wv_reg[row][col] <= 8'sd0;
                    wo_reg[row][col] <= 8'sd0;

                    output_reg[row][col] <= 8'sd0;
                end
            end

            for (int col = 0; col < 4; col++) begin
                gamma_reg[col] <= 8'sd0;
                beta_reg[col] <= 8'sd0;
            end
        end
        else begin
            case (state)

                IDLE: begin
                    if (start) begin
                        for (int row = 0; row < 4; row++) begin
                            for (int col = 0; col < 4; col++) begin
                                x_reg[row][col]  <= X[row][col];
                                    wq_reg[row][col] <= WQ[row][col];
                                    wk_reg[row][col] <= WK[row][col];
                                    wv_reg[row][col] <= WV[row][col];
                                    wo_reg[row][col] <= WO8[row][col];
                            end
                        end

                            for (int col = 0; col < 4; col++) begin
                                gamma_reg[col] <= gamma[col];
                                beta_reg[col]  <= beta[col];
                            end

                            state <= START_ATTENTION;
                    end
                end
                
                START_ATTENTION: begin
                    state <= WAIT_ATTENTION;
                end

                WAIT_ATTENTION: begin
                    if (attention_done)
                        state <= START_NORM;
                end

                START_NORM: begin
                    state <= WAIT_NORM;
                end

                WAIT_NORM: begin
                    if (norm_done)
                        state <= STORE_OUTPUT;
                end

                STORE_OUTPUT: begin
                    for (int row = 0; row < 4; row++) begin
                        for (int col = 0; col < 4; col++) begin
                            output_reg[row][col] <= norm_result[row][col];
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