`timescale 1ns/1ps

module Attention_Frontend #(
    parameter int unsigned SHIFT = 4
) (
    input wire clk,
    input wire reset, 
    input wire start,

    input wire signed [7:0] X [0:3][0:3],
    input wire signed [7:0] WQ [0:3][0:3],
    input wire signed [7:0] WK [0:3][0:3],
    input wire signed [7:0] WV [0:3][0:3],

    output wire signed [31:0] S32 [0:3][0:3],
    output wire signed [7:0] V8 [0:3][0:3],

    output logic busy,
    output logic done
);

    logic signed [7:0] X_reg [0:3][0:3];
    logic signed [7:0] WQ_reg [0:3][0:3];
    logic signed [7:0] WK_reg [0:3][0:3];
    logic signed [7:0] WV_reg [0:3][0:3];

    wire signed [7:0] Q8 [0:3][0:3];
    wire signed [7:0] K8 [0:3][0:3];

    logic qkv_start;
    logic attention_start;

    wire qkv_done;
    wire attention_done;

    typedef enum logic [2:0] {
        IDLE,
        START_QKV,
        WAIT_QKV,
        START_ATTENTION,
        WAIT_ATTENTION,
        DONE
    } state_t;
    state_t state;

    QKV_Requantization #(
        .SHIFT(SHIFT)
    ) u_qkv (
        .clk  (clk),
        .reset(reset),
        .start(qkv_start),

        .X (X_reg),
        .WQ(WQ_reg),
        .WK(WK_reg),
        .WV(WV_reg),

        .Q8(Q8),
        .K8(K8),
        .V8(V8),

        .done(qkv_done)
    );

    Attention_Scores u_attention(
        .clk  (clk),
        .reset(reset),
        .start(attention_start),

        .Q8(Q8),
        .K8(K8),

        .S32(S32),

        .done(attention_done)
    );

    always_comb begin
        qkv_start = (state == START_QKV);
        attention_start = (state == START_ATTENTION);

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
                end
            end
        end

        else begin
            case (state)
                
                IDLE: begin
                    if (start) begin
                        state <= START_QKV;
                        // Capture all inputs for this request.
                        for (int row = 0; row < 4; row++) begin
                            for (int col = 0; col < 4; col++) begin
                                X_reg [row][col] <= X [row][col];
                                WQ_reg[row][col] <= WQ[row][col];
                                WK_reg[row][col] <= WK[row][col];
                                WV_reg[row][col] <= WV[row][col];
                            end
                        end
                    end
                end

                START_QKV:
                    state <= WAIT_QKV;
                
                WAIT_QKV: begin
                    if (qkv_done)
                        state <= START_ATTENTION;
                end

                START_ATTENTION:
                    state <= WAIT_ATTENTION;
                
                WAIT_ATTENTION: begin
                    if (attention_done)
                        state <= DONE;
                end

                DONE:
                    state <= IDLE;
                
                default:
                    state <= IDLE;
                
            endcase
        end
    end

endmodule
