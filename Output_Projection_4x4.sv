`timescale 1ns/1ps

module Output_Projection_4x4 #(
    parameter int unsigned SHIFT = 4
) (
    input wire clk,
    input wire reset,
    input wire start,

    input wire signed [7:0] context8 [0:3][0:3],
    input wire signed [7:0] WO8 [0:3][0:3],

    output wire signed [7:0] Y8 [0:3][0:3],

    output logic busy,
    output logic done
);

    typedef enum logic [2:0] {
        IDLE,
        START_MULT,
        WAIT_MULT,
        STORE_OUTPUT,
        DONE
    } state_t;

    state_t state;

    logic signed [7:0] context_reg [0:3][0:3];
    logic signed [7:0] wo_reg [0:3][0:3];

    logic signed [7:0] y_reg [0:3][0:3];

    wire signed [31:0] Y32 [0:3][0:3];
    wire signed [7:0] y_quantized [0:3][0:3];

    logic mult_start;
    wire mult_done;

    generate
        for (genvar row = 0; row < 4; row++) begin : g_output_rows
            for (genvar col = 0; col < 4; col++) begin : g_output_cols

                assign Y8[row][col] = y_reg[row][col];

            end
        end
    endgenerate

    Matrix_Mult_4x4 matrix_mult (
        .clk(clk),
        .reset(reset),
        .start(mult_start),

        // Matrix A: captured context.
        .A00(context_reg[0][0]),
        .A01(context_reg[0][1]),
        .A02(context_reg[0][2]),
        .A03(context_reg[0][3]),

        .A10(context_reg[1][0]),
        .A11(context_reg[1][1]),
        .A12(context_reg[1][2]),
        .A13(context_reg[1][3]),

        .A20(context_reg[2][0]),
        .A21(context_reg[2][1]),
        .A22(context_reg[2][2]),
        .A23(context_reg[2][3]),

        .A30(context_reg[3][0]),
        .A31(context_reg[3][1]),
        .A32(context_reg[3][2]),
        .A33(context_reg[3][3]),

        // Matrix B: output-projection weights.
        .B00(wo_reg[0][0]),
        .B01(wo_reg[0][1]),
        .B02(wo_reg[0][2]),
        .B03(wo_reg[0][3]),

        .B10(wo_reg[1][0]),
        .B11(wo_reg[1][1]),
        .B12(wo_reg[1][2]),
        .B13(wo_reg[1][3]),

        .B20(wo_reg[2][0]),
        .B21(wo_reg[2][1]),
        .B22(wo_reg[2][2]),
        .B23(wo_reg[2][3]),

        .B30(wo_reg[3][0]),
        .B31(wo_reg[3][1]),
        .B32(wo_reg[3][2]),
        .B33(wo_reg[3][3]),

        // Matrix C: signed 32-bit results.
        .C00(Y32[0][0]),
        .C01(Y32[0][1]),
        .C02(Y32[0][2]),
        .C03(Y32[0][3]),

        .C10(Y32[1][0]),
        .C11(Y32[1][1]),
        .C12(Y32[1][2]),
        .C13(Y32[1][3]),

        .C20(Y32[2][0]),
        .C21(Y32[2][1]),
        .C22(Y32[2][2]),
        .C23(Y32[2][3]),

        .C30(Y32[3][0]),
        .C31(Y32[3][1]),
        .C32(Y32[3][2]),
        .C33(Y32[3][3]),

        .done(mult_done)
    );

    generate
        for (genvar row = 0; row < 4; row++) begin : g_quant_rows
            for (genvar col = 0; col < 4; col++) begin : g_quant_cols

                requantizer #(
                    .SHIFT(SHIFT)
                ) u_requantizer (
                    .data_in(Y32[row][col]),
                    .data_out(y_quantized[row][col])
                );

            end
        end
    endgenerate

    always_comb begin
        mult_start = (state == START_MULT);

        busy = (state != IDLE);
        done = (state == DONE);
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;

            for (int row = 0; row < 4; row++) begin
                for (int col = 0; col < 4; col++) begin
                    context_reg[row][col] <= 8'sd0;
                    wo_reg[row][col] <= 8'sd0;
                    y_reg[row][col] <= 8'sd0;
                end
            end
        end
        else begin
            case (state)

                IDLE: begin
                    if (start) begin
                        // Capture inputs only when accepting
                        // a new request in IDLE.
                        for (int row = 0; row < 4; row++) begin
                            for (int col = 0; col < 4; col++) begin
                                context_reg[row][col] <= context8[row][col];

                                wo_reg[row][col] <=
                                    WO8[row][col];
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
                            y_reg[row][col] <= y_quantized[row][col];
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