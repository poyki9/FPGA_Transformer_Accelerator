`timescale 1ns/1ps

module Attention_Weights_Top #(
    parameter int unsigned SHIFT = 4
) (
    input wire clk,
    input wire reset,
    input wire start,

    input wire signed [7:0] X [0:3][0:3],
    input wire signed [7:0] WQ [0:3][0:3],
    input wire signed [7:0] WK [0:3][0:3],
    input wire signed [7:0] WV [0:3][0:3],

    output wire [15:0] attention_weights [0:3][0:3],
    output wire signed [7:0] V8 [0:3][0:3],

    output logic busy,
    output logic done
);

    logic signed [7:0] X_reg  [0:3][0:3];
    logic signed [7:0] WQ_reg [0:3][0:3];
    logic signed [7:0] WK_reg [0:3][0:3];
    logic signed [7:0] WV_reg [0:3][0:3];

    wire signed [31:0] scores [0:3][0:3];
    wire signed [31:0] scaled_logits [0:3][0:3];

    wire signed [7:0] frontend_v [0:3][0:3];
    logic signed [7:0] v_reg [0:3][0:3];

    logic frontend_start;
    wire frontend_busy;
    wire frontend_done;

    logic softmax_start;
    wire softmax_busy;
    wire softmax_done;

    generate
        for (genvar row = 0; row < 4; row++) begin : g_v_rows
            for (genvar col = 0; col < 4; col++) begin : g_v_cols

                assign V8[row][col] = v_reg[row][col];
            end
        end
    endgenerate

    Attention_Frontend #(
        .SHIFT(SHIFT)
    ) u_frontend (
        .clk(clk),
        .reset(reset),
        .start(frontend_start),

        .X(X_reg),
        .WQ(WQ_reg),
        .WK(WK_reg),
        .WV(WV_reg),

        .S32(scores),
        .V8(frontend_v),

        .busy(frontend_busy),
        .done(frontend_done)
    );

    Score_Scale_4x4 u_score_scale (
        .scores(scores),
        .logits(scaled_logits)
    );

    Softmax_Matrix_4x4 u_softmax (
    .clk(clk),
    .reset(reset),
    .start(softmax_start),

    .logits(scaled_logits),
    .attention_weights(attention_weights),

    .busy(softmax_busy),
    .done(softmax_done)
    );

    typedef enum logic [2:0] {
        IDLE,
        START_FRONTEND,
        WAIT_FRONTEND,
        START_SOFTMAX,
        WAIT_SOFTMAX,
        DONE
    } state_t;

    state_t state;

    always_comb begin
        frontend_start = (state == START_FRONTEND);
        softmax_start = (state == START_SOFTMAX);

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
                    v_reg [row][col] <= 8'sd0;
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
                            end
                        end
                        state <= START_FRONTEND;
                    end
                end

                START_FRONTEND: begin
                    state <= WAIT_FRONTEND;
                end

                WAIT_FRONTEND: begin
                    if (frontend_done) begin
                        for (int row = 0; row < 4; row++) begin
                            for (int col = 0; col < 4; col++) begin
                                v_reg[row][col] <= frontend_v[row][col];
                            end
                        end

                        state <= START_SOFTMAX;
                    end
                end

                START_SOFTMAX: begin
                    state <= WAIT_SOFTMAX;
                end

                WAIT_SOFTMAX: begin
                    if (softmax_done)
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
