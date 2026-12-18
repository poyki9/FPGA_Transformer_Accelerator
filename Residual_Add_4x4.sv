`timescale 1ns/1ps

module Residual_Add_4x4 (
    input wire signed [7:0] X8 [0:3][0:3],
    input wire signed [7:0] Y8 [0:3][0:3],

    output wire signed [7:0] R8 [0:3][0:3]
);

    generate
        for (genvar row = 0; row < 4; row++) begin : g_rows
            for (genvar col = 0; col < 4; col++) begin : g_cols
                wire signed [8:0] sum;
                assign sum = $signed({X8[row][col][7], X8[row][col]}) + $signed({Y8[row][col][7], Y8[row][col]});

                assign R8[row][col] = (sum > 9'sd127) ? 8'sh7F :
                    (sum < -9'sd128) ? 8'sh80 : sum [7:0];

            end
        end
    endgenerate
endmodule

module Attention_Residual_Top #(
    parameter int unsigned SHIFT = 4
) (
    input wire clk,
    input wire reset,
    input wire start,

    input wire signed [7:0] X [0:3][0:3],
    input wire signed [7:0] WQ [0:3][0:3],
    input wire signed [7:0] WK [0:3][0:3],
    input wire signed [7:0] WV [0:3][0:3],
    input wire signed [7:0] WO8 [0:3][0:3],

    output wire signed [7:0] R8 [0:3][0:3],
    output logic busy,
    output logic done
);

    logic signed [7:0] X_reg [0:3][0:3];
    logic signed [7:0] WQ_reg [0:3][0:3];
    logic signed [7:0] WK_reg [0:3][0:3];
    logic signed [7:0] WV_reg [0:3][0:3];
    logic signed [7:0] WO_reg [0:3][0:3];
    
    wire signed [7:0] projected_Y8 [0:3][0:3];
    wire signed [7:0] residual_comb [0:3][0:3];

    logic signed [7:0] residual_reg [0:3][0:3];

    logic attention_start;
    wire attention_busy;
    wire attention_done;

    Attention_Output_Top #(
        .SHIFT(SHIFT)
    ) u_attention_output (
        .clk(clk),
        .reset(reset),
        .start(attention_start),

        .X(X_reg),
        .WQ(WQ_reg),
        .WK(WK_reg),
        .WV(WV_reg),
        .WO8(WO_reg),

        // Projected attention output.
        .Y8(projected_Y8),

        // Control signals.
        .busy(attention_busy),
        .done(attention_done)
    );

    Residual_Add_4x4 u_residual (
        .X8(X_reg),
        .Y8(projected_Y8),
        .R8(residual_comb)
    );

    typedef enum logic [2:0] {
        IDLE,
        START_ATTENTION,
        WAIT_ATTENTION,
        STORE_RESIDUAL,
        DONE
    } state_t;
    state_t state;

    always_comb begin
        attention_start = (state == START_ATTENTION);
        busy = (state != IDLE);
        done = (state == DONE);
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;

            for (int row = 0; row < 4; row++) begin
                for (int col = 0; col < 4; col++) begin
                    X_reg[row][col] <= 8'sd0;
                    WQ_reg[row][col] <= 8'sd0;
                    WK_reg[row][col] <= 8'sd0;
                    WV_reg[row][col] <= 8'sd0;
                    WO_reg[row][col] <= 8'sd0;
                    residual_reg[row][col] <= 8'sd0;
                end
            end
        end

        else begin
            case (state)
                IDLE: begin
                    if (start) begin
                        for (int row = 0; row < 4; row++) begin
                            for (int col = 0; col < 4; col++) begin
                                X_reg[row][col] <= X[row][col];
                                WQ_reg[row][col] <= WQ[row][col];
                                WK_reg[row][col] <= WK[row][col];
                                WV_reg[row][col] <= WV[row][col];
                                WO_reg[row][col]<= WO8[row][col];
                            end
                        end
                        state <= START_ATTENTION;
                    end
                end

                START_ATTENTION: begin
                    state <= WAIT_ATTENTION;
                end

                WAIT_ATTENTION: begin
                    if (attention_done)
                        state <= STORE_RESIDUAL;
                end

                STORE_RESIDUAL: begin
                    for (int row = 0; row < 4; row++) begin
                        for (int col = 0; col < 4; col++) begin
                            residual_reg[row][col] <= residual_comb[row][col];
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

    generate
        for (genvar row = 0; row < 4; row++) begin : g_output_rows
            for (genvar col = 0; col < 4; col++) begin : g_output_cols
                assign R8[row][col] = residual_reg[row][col];
            end
        end
    endgenerate
endmodule