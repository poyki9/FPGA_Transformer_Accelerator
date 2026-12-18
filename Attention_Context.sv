`timescale 1ns/1ps

// context8 = saturate_int8(floor((attention_weights * V8) / 256)).
//
// Attention weights are unsigned.
// V8 and context8 are signed.
//
// Accept a one-cycle start pulse only when busy=0.

module Attention_Context_4x4 (
    input wire clk,
    input wire reset,
    input wire start,

    input wire [15:0] attention_weights [0:3][0:3],
    input wire signed [7:0] V8 [0:3][0:3],

    output wire signed [7:0] context8 [0:3][0:3],

    output logic busy,
    output logic done
);

    // --------------------------------------------------
    // FSM states
    // --------------------------------------------------

    typedef enum logic [2:0] {
        IDLE,
        CLEAR_ACC,
        ACCUMULATE,
        STORE_RESULT,
        DONE
    } state_t;

    state_t state;

    // --------------------------------------------------
    // Captured inputs and output registers
    // --------------------------------------------------

    logic [15:0] weights_reg [0:3][0:3];
    logic signed [7:0] v_reg [0:3][0:3];
    logic signed [7:0] context_reg [0:3][0:3];

    // --------------------------------------------------
    // Computation indices
    // --------------------------------------------------

    logic [1:0] row_index;
    logic [1:0] col_index;
    logic [1:0] inner_index;

    logic signed [31:0] accumulator;

    // --------------------------------------------------
    // Multiplier connections
    // --------------------------------------------------

    wire signed [16:0] selected_weight;
    wire signed [7:0] selected_value;

    wire signed [24:0] product;
    wire signed [31:0] product_extended;

    wire signed [31:0] shifted_result;
    logic signed [7:0] quantized_result;

    // Add a leading zero before interpreting the
    // unsigned weight as a positive signed value.
    assign selected_weight =
        $signed({
            1'b0,
            weights_reg[row_index][inner_index]
        });

    assign selected_value =
        v_reg[inner_index][col_index];

    assign product =
        selected_weight * selected_value;

    // Sign-extend the 25-bit product to 32 bits.
    assign product_extended =
        {{7{product[24]}}, product};

    // Remove the attention-weight scale factor of 256.
    assign shifted_result =
        accumulator >>> 8;

    // --------------------------------------------------
    // Saturation
    // --------------------------------------------------

    always_comb begin
        if (shifted_result > 32'sd127)
            quantized_result = 8'sh7F;
        else if (shifted_result < -32'sd128)
            quantized_result = 8'sh80;
        else
            quantized_result = shifted_result;
    end

    // --------------------------------------------------
    // Output connections
    // --------------------------------------------------

    generate
        for (genvar r = 0; r < 4; r++) begin : g_rows
            for (genvar c = 0; c < 4; c++) begin : g_cols

                assign context8[r][c] =
                    context_reg[r][c];

            end
        end
    endgenerate

    // --------------------------------------------------
    // Control outputs
    // --------------------------------------------------

    always_comb begin
        busy = (state != IDLE);
        done = (state == DONE);
    end

    // --------------------------------------------------
    // Sequential control and datapath
    // --------------------------------------------------

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;

            row_index <= 2'd0;
            col_index <= 2'd0;
            inner_index <= 2'd0;

            accumulator <= 32'sd0;

            for (int r = 0; r < 4; r++) begin
                for (int c = 0; c < 4; c++) begin
                    weights_reg[r][c] <= 16'd0;
                    v_reg[r][c] <= 8'sd0;
                    context_reg[r][c] <= 8'sd0;
                end
            end
        end
        else begin
            case (state)

                IDLE: begin
                    if (start) begin
                        // Capture both input matrices.
                        for (int r = 0; r < 4; r++) begin
                            for (int c = 0; c < 4; c++) begin
                                weights_reg[r][c] <=
                                    attention_weights[r][c];

                                v_reg[r][c] <= V8[r][c];
                            end
                        end

                        row_index <= 2'd0;
                        col_index <= 2'd0;
                        inner_index <= 2'd0;

                        state <= CLEAR_ACC;
                    end
                end

                CLEAR_ACC: begin
                    accumulator <= 32'sd0;
                    inner_index <= 2'd0;

                    state <= ACCUMULATE;
                end

                ACCUMULATE: begin
                    accumulator <=
                        accumulator + product_extended;

                    if (inner_index == 2'd3)
                        state <= STORE_RESULT;
                    else
                        inner_index <= inner_index + 2'd1;
                end

                STORE_RESULT: begin
                    // The fourth product was accumulated
                    // on the previous rising edge.
                    context_reg[row_index][col_index] <=
                        quantized_result;

                    if (col_index == 2'd3) begin
                        col_index <= 2'd0;

                        if (row_index == 2'd3) begin
                            state <= DONE;
                        end
                        else begin
                            row_index <= row_index + 2'd1;
                            state <= CLEAR_ACC;
                        end
                    end
                    else begin
                        col_index <= col_index + 2'd1;
                        state <= CLEAR_ACC;
                    end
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