`timescale 1ns/1ps

module FFN_Linear_4x4 #(
    parameter int unsigned SHIFT = 4
) (
    input  wire clk,
    input  wire reset,
    input  wire start,

    input  wire signed [7:0] A8    [0:3][0:3],
    input  wire signed [7:0] W8    [0:3][0:3],
    input  wire signed [7:0] bias8 [0:3],

    output wire signed [7:0] Y8    [0:3][0:3],

    output wire busy,
    output wire done
);

    typedef enum logic [2:0] {
        IDLE,
        START_MULT,
        WAIT_MULT,
        STORE_OUTPUT,
        DONE
    } state_t;

    state_t state;

    // Hold the accepted inputs for the entire request.
    logic signed [7:0] a_reg    [0:3][0:3];
    logic signed [7:0] w_reg    [0:3][0:3];
    logic signed [7:0] bias_reg [0:3];

    // Hold the last completed result.
    logic signed [7:0] y_reg [0:3][0:3];

    wire signed [31:0] product32 [0:3][0:3];
    wire signed [7:0]  quantized [0:3][0:3];

    wire mult_start;
    wire mult_done;

    assign mult_start = (state == START_MULT);
    assign busy       = (state != IDLE);
    assign done       = (state == DONE);

    Matrix_Mult_4x4 u_mult (
        .clk   (clk),
        .reset (reset),
        .start (mult_start),

        .A00(a_reg[0][0]), .A01(a_reg[0][1]),
        .A02(a_reg[0][2]), .A03(a_reg[0][3]),

        .A10(a_reg[1][0]), .A11(a_reg[1][1]),
        .A12(a_reg[1][2]), .A13(a_reg[1][3]),

        .A20(a_reg[2][0]), .A21(a_reg[2][1]),
        .A22(a_reg[2][2]), .A23(a_reg[2][3]),

        .A30(a_reg[3][0]), .A31(a_reg[3][1]),
        .A32(a_reg[3][2]), .A33(a_reg[3][3]),

        .B00(w_reg[0][0]), .B01(w_reg[0][1]),
        .B02(w_reg[0][2]), .B03(w_reg[0][3]),

        .B10(w_reg[1][0]), .B11(w_reg[1][1]),
        .B12(w_reg[1][2]), .B13(w_reg[1][3]),

        .B20(w_reg[2][0]), .B21(w_reg[2][1]),
        .B22(w_reg[2][2]), .B23(w_reg[2][3]),

        .B30(w_reg[3][0]), .B31(w_reg[3][1]),
        .B32(w_reg[3][2]), .B33(w_reg[3][3]),

        .C00(product32[0][0]), .C01(product32[0][1]),
        .C02(product32[0][2]), .C03(product32[0][3]),

        .C10(product32[1][0]), .C11(product32[1][1]),
        .C12(product32[1][2]), .C13(product32[1][3]),

        .C20(product32[2][0]), .C21(product32[2][1]),
        .C22(product32[2][2]), .C23(product32[2][3]),

        .C30(product32[3][0]), .C31(product32[3][1]),
        .C32(product32[3][2]), .C33(product32[3][3]),

        .done(mult_done)
    );

    generate
        for (genvar col = 0; col < 4; col++) begin : g_col
            wire signed [31:0] bias_wide;
            wire signed [31:0] bias_aligned;

            // Sign-extend before shifting so the bias has room to grow.
            assign bias_wide    = {{24{bias_reg[col][7]}}, bias_reg[col]};
            assign bias_aligned = bias_wide <<< SHIFT;

            for (genvar row = 0; row < 4; row++) begin : g_row
                wire signed [31:0] biased_sum;

                assign biased_sum = product32[row][col] + bias_aligned;

                requantizer #(
                    .SHIFT(SHIFT)
                ) u_requantizer (
                    .data_in  (biased_sum),
                    .data_out (quantized[row][col])
                );

                assign Y8[row][col] = y_reg[row][col];
            end
        end
    endgenerate

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;

            for (int col = 0; col < 4; col++) begin
                bias_reg[col] <= 8'sd0;
            end

            for (int row = 0; row < 4; row++) begin
                for (int col = 0; col < 4; col++) begin
                    a_reg[row][col] <= 8'sd0;
                    w_reg[row][col] <= 8'sd0;
                    y_reg[row][col] <= 8'sd0;
                end
            end
        end else begin
            case (state)
                IDLE: begin
                    if (start) begin
                        for (int col = 0; col < 4; col++) begin
                            bias_reg[col] <= bias8[col];
                        end

                        for (int row = 0; row < 4; row++) begin
                            for (int col = 0; col < 4; col++) begin
                                a_reg[row][col] <= A8[row][col];
                                w_reg[row][col] <= W8[row][col];
                            end
                        end

                        state <= START_MULT;
                    end
                end

                START_MULT: begin
                    state <= WAIT_MULT;
                end

                WAIT_MULT: begin
                    if (mult_done)
                        state <= STORE_OUTPUT;
                end

                STORE_OUTPUT: begin
                    for (int row = 0; row < 4; row++) begin
                        for (int col = 0; col < 4; col++) begin
                            y_reg[row][col] <= quantized[row][col];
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