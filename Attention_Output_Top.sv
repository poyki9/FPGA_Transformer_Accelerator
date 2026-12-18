`timescale 1ns/1ps

module Attention_Output_Top #(
    parameter int unsigned SHIFT = 4
) (
    input wire clk,
    input wire reset,
    input wire start,

    input wire signed [7:0] X   [0:3][0:3],
    input wire signed [7:0] WQ  [0:3][0:3],
    input wire signed [7:0] WK  [0:3][0:3],
    input wire signed [7:0] WV  [0:3][0:3],
    input wire signed [7:0] WO8 [0:3][0:3],

    output wire signed [7:0] Y8 [0:3][0:3],

    output logic busy,
    output logic done
);

    logic signed [7:0] X_reg  [0:3][0:3];
    logic signed [7:0] WQ_reg [0:3][0:3];
    logic signed [7:0] WK_reg [0:3][0:3];
    logic signed [7:0] WV_reg [0:3][0:3];
    logic signed [7:0] WO_reg [0:3][0:3];

    wire signed [7:0] context8 [0:3][0:3];

    logic attention_start;
    wire attention_busy;
    wire attention_done;

    logic projection_start;
    wire projection_busy;
    wire projection_done;

    Single_Head_Attention_Top #(
        .SHIFT(SHIFT)
    ) u_attention (
        .clk(clk),
        .reset(reset),
        .start(attention_start),

        .X(X_reg),
        .WQ(WQ_reg),
        .WK(WK_reg),
        .WV(WV_reg),

        .context8(context8),

        .busy(attention_busy),
        .done(attention_done)
    );

    Output_Projection_4x4 #(
        .SHIFT(SHIFT)
    ) u_projection (
        .clk(clk),
        .reset(reset),
        .start(projection_start),

        .context8(context8),
        .WO8(WO_reg),

        .Y8(Y8),

        .busy(projection_busy),
        .done(projection_done)
    );

    typedef enum logic [2:0] {
        IDLE,
        START_ATTENTION,
        WAIT_ATTENTION,
        START_PROJECTION,
        WAIT_PROJECTION,
        DONE
    } state_t;

    state_t state;

    always_comb begin
        attention_start = (state == START_ATTENTION);
        projection_start = (state == START_PROJECTION);
        busy = (state != IDLE);
        done = (state == DONE);
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;

            for (int row = 0; row < 4; row++) begin
                for (int col = 0; col < 4; col++) begin
                    X_reg [row][col] <= 8'sd0;
                    WQ_reg[row][col] <= 8'sd0;
                    WK_reg[row][col] <= 8'sd0;
                    WV_reg[row][col] <= 8'sd0;
                    WO_reg[row][col] <= 8'sd0;
                end
            end
        end
        else begin
            case (state)
                IDLE: begin
                    if (start) begin
                        for (int row = 0; row < 4; row++) begin
                            for (int col = 0; col < 4; col++) begin
                                X_reg [row][col] <= X [row][col];
                                WQ_reg[row][col] <= WQ[row][col];
                                WK_reg[row][col] <= WK[row][col];
                                WV_reg[row][col] <= WV[row][col];
                                WO_reg[row][col] <= WO8[row][col];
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
                        state <= START_PROJECTION;
                end

                START_PROJECTION: begin
                    state <= WAIT_PROJECTION;
                end

                WAIT_PROJECTION: begin
                    if (projection_done)
                        state <= DONE;
                end

                default: begin
                    state <= IDLE;
                end
            endcase
        end
    end 
endmodule