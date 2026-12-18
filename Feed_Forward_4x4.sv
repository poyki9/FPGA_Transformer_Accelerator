`timescale 1ns/1ps

module Feed_Forward_4x4 #(
    parameter int unsigned SHIFT = 4
) (
    input wire clk,
    input wire reset,
    input wire start,

    input wire signed [7:0] N8 [0:3][0:3],

    input wire signed [7:0] W1 [0:3][0:3],
    input wire signed [7:0] b1 [0:3],

    input wire signed [7:0] W2 [0:3][0:3],
    input wire signed [7:0] b2 [0:3],

    output wire signed [7:0] F8 [0:3][0:3],

    output wire busy,
    output wire done
);

    typedef enum logic [2:0] {
        IDLE,
        START_LINEAR1,
        WAIT_LINEAR1,
        START_LINEAR2,
        WAIT_LINEAR2,
        STORE_OUTPUT,
        DONE
    } state_t;

    state_t state;

    // Capture the entire request when start is accepted.
    logic signed [7:0] n_reg  [0:3][0:3];
    logic signed [7:0] w1_reg [0:3][0:3];
    logic signed [7:0] w2_reg [0:3][0:3];
    logic signed [7:0] b1_reg [0:3];
    logic signed [7:0] b2_reg [0:3];

    // Hold the last completed FFN result.
    logic signed [7:0] f_reg [0:3][0:3];

    wire signed [7:0] hidden_linear [0:3][0:3];
    wire signed [7:0] hidden_relu   [0:3][0:3];
    wire signed [7:0] linear2_out   [0:3][0:3];

    wire linear1_start;
    wire linear1_done;
    wire linear2_start;
    wire linear2_done;

    assign linear1_start = (state == START_LINEAR1);
    assign linear2_start = (state == START_LINEAR2);

    assign busy = (state != IDLE);
    assign done = (state == DONE);

    FFN_Linear_4x4 #(
        .SHIFT(SHIFT)
    ) u_linear1 (
        .clk   (clk),
        .reset (reset),
        .start (linear1_start),

        .A8    (n_reg),
        .W8    (w1_reg),
        .bias8 (b1_reg),
        .Y8    (hidden_linear),

        .busy  (),
        .done  (linear1_done)
    );

    generate
        for (genvar row = 0; row < 4; row++) begin : g_rows
            for (genvar col = 0; col < 4; col++) begin : g_cols

                // Bit 7 is the sign bit of the signed 8-bit result.
                assign hidden_relu[row][col] =
                    hidden_linear[row][col][7]
                        ? 8'sd0
                        : hidden_linear[row][col];

                assign F8[row][col] = f_reg[row][col];

            end
        end
    endgenerate

    FFN_Linear_4x4 #(
        .SHIFT(SHIFT)
    ) u_linear2 (
        .clk   (clk),
        .reset (reset),
        .start (linear2_start),

        .A8    (hidden_relu),
        .W8    (w2_reg),
        .bias8 (b2_reg),
        .Y8    (linear2_out),

        .busy  (),
        .done  (linear2_done)
    );

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;

            for (int col = 0; col < 4; col++) begin
                b1_reg[col] <= 8'sd0;
                b2_reg[col] <= 8'sd0;
            end

            for (int row = 0; row < 4; row++) begin
                for (int col = 0; col < 4; col++) begin
                    n_reg[row][col]  <= 8'sd0;
                    w1_reg[row][col] <= 8'sd0;
                    w2_reg[row][col] <= 8'sd0;
                    f_reg[row][col]  <= 8'sd0;
                end
            end
        end else begin
            case (state)
                IDLE: begin
                    if (start) begin
                        for (int col = 0; col < 4; col++) begin
                            b1_reg[col] <= b1[col];
                            b2_reg[col] <= b2[col];
                        end

                        for (int row = 0; row < 4; row++) begin
                            for (int col = 0; col < 4; col++) begin
                                n_reg[row][col]  <= N8[row][col];
                                w1_reg[row][col] <= W1[row][col];
                                w2_reg[row][col] <= W2[row][col];
                            end
                        end

                        state <= START_LINEAR1;
                    end
                end

                START_LINEAR1: begin
                    state <= WAIT_LINEAR1;
                end

                WAIT_LINEAR1: begin
                    if (linear1_done)
                        state <= START_LINEAR2;
                end

                START_LINEAR2: begin
                    state <= WAIT_LINEAR2;
                end

                WAIT_LINEAR2: begin
                    if (linear2_done)
                        state <= STORE_OUTPUT;
                end

                STORE_OUTPUT: begin
                    for (int row = 0; row < 4; row++) begin
                        for (int col = 0; col < 4; col++) begin
                            f_reg[row][col] <= linear2_out[row][col];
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