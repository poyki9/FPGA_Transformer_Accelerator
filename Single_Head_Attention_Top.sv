`timescale 1ns/1ps

module Single_Head_Attention_Top #(
    parameter int unsigned SHIFT = 4
) (
    input wire clk,
    input wire reset,
    input wire start,

    input wire signed [7:0] X  [0:3][0:3],
    input wire signed [7:0] WQ [0:3][0:3],
    input wire signed [7:0] WK [0:3][0:3],
    input wire signed [7:0] WV [0:3][0:3],

    output wire signed [7:0] context8 [0:3][0:3],

    output logic busy,
    output logic done
);

    logic signed [7:0] X_reg  [0:3][0:3];
    logic signed [7:0] WQ_reg [0:3][0:3];
    logic signed [7:0] WK_reg [0:3][0:3];
    logic signed [7:0] WV_reg [0:3][0:3];

    wire [15:0] attention_weights [0:3][0:3];
    wire signed [7:0] V8 [0:3][0:3];

    logic weights_start;
    wire weights_busy;
    wire weights_done;

    logic context_start;
    wire context_busy;
    wire context_done;

    Attention_Weights_Top #(
        .SHIFT(SHIFT)
    ) u_weights (
        .clk(clk),
        .reset(reset),
        .start(weights_start),

        .X(X_reg),
        .WQ(WQ_reg),
        .WK(WK_reg),
        .WV(WV_reg),

        .attention_weights(attention_weights),
        .V8(V8),

        .busy(weights_busy),
        .done(weights_done)
    );

    Attention_Context_4x4 u_context (
        .clk(clk),
        .reset(reset),
        .start(context_start),

        .attention_weights(attention_weights),
        .V8(V8),

        .context8(context8),

        .busy(context_busy),
        .done(context_done)
    );

    typedef enum logic [2:0] {
        IDLE,
        START_WEIGHTS,
        WAIT_WEIGHTS,
        START_CONTEXT,
        WAIT_CONTEXT,
        DONE
    } state_t;

    state_t state;

    always_comb begin
        weights_start = (state == START_WEIGHTS);
        context_start = (state == START_CONTEXT);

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
                end
            end
        end
        else begin
            case (state)

                IDLE: begin
                    if (start) begin
                        for (int row = 0; row < 4; row++) begin
                            for (int col = 0; col < 4; col++) begin
                                X_reg [row][col] <= X[row][col];
                                WQ_reg[row][col] <= WQ[row][col];
                                WK_reg[row][col] <= WK[row][col];
                                WV_reg[row][col] <= WV[row][col];
                            end
                        end
                        state <= START_WEIGHTS;
                    end
                end

                START_WEIGHTS: begin
                    state <= WAIT_WEIGHTS;
                end

                WAIT_WEIGHTS: begin
                    if (weights_done)
                        state <= START_CONTEXT;
                end

                START_CONTEXT: begin
                    state <= WAIT_CONTEXT;
                end

                WAIT_CONTEXT: begin
                    if (context_done)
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