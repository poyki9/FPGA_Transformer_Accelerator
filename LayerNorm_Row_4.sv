`timescale 1ns/1ps

module LayerNorm_Row_4 (
    input wire clk,
    input wire reset,
    input wire start,

    input wire signed [7:0] row_in [0:3],
    input wire signed [7:0] gamma  [0:3],
    input wire signed [7:0] beta   [0:3],

    output wire signed [7:0] row_out [0:3],
    output wire busy,
    output wire done
);

    typedef enum logic [3:0] {
        IDLE,
        SUM_INPUTS,
        CENTER,
        CLEAR_SQUARE_SUM,
        COMPUTE_SQUARE,
        ACCUM_SQUARES,
        PREPARE_SQRT,
        START_SQRT,
        WAIT_SQRT,
        START_DIV,
        WAIT_DIV,
        AFFINE_MULT,
        AFFINE_STORE,
        DONE
    } state_t;

    state_t state;

    logic signed [7:0] input_reg  [0:3];
    logic signed [7:0] gamma_reg  [0:3];
    logic signed [7:0] beta_reg   [0:3];
    logic signed [7:0] output_reg [0:3];

    logic signed [31:0] row_sum;
    logic signed [31:0] centered [0:3];
    logic [19:0] square_sum;
    logic [19:0] square_reg;
    logic [63:0] sqrt_radicand;
    logic [1:0] index;

    // The normalized result has magnitude at most 32.
    logic signed [6:0] normalized [0:3];

    wire signed [31:0] input_extended [0:3];

    generate
        for (genvar i = 0; i < 4; i++) begin : g_extend
            assign input_extended[i] = {{24{input_reg[i][7]}}, input_reg[i]};
            assign row_out[i] = output_reg[i];
        end
    endgenerate

    assign busy = (state != IDLE);
    assign done = (state == DONE);

    wire signed [10:0] centered_for_square;
    wire signed [21:0] centered_square;

    // Centered values range from -765 to +765.
    assign centered_for_square = centered[index][10:0];
    assign centered_square     = centered_for_square * centered_for_square;

    wire sqrt_start;
    wire sqrt_busy;
    wire sqrt_done;
    wire [31:0] sqrt_result;

    assign sqrt_start = (state == START_SQRT);

    Integer_Sqrt_64 u_sqrt (
        .clk      (clk),
        .reset    (reset),
        .start    (sqrt_start),
        .radicand (sqrt_radicand),
        .root     (sqrt_result),
        .busy     (sqrt_busy),
        .done     (sqrt_done)
    );

    wire signed [23:0] centered_for_div;
    wire signed [23:0] div_numerator;
    wire signed [31:0] div_quotient;
    wire div_start;
    wire div_done;

    // The centered value scaled by 8192 fits in the signed 24-bit input.
    assign centered_for_div = {{13{centered[index][10]}}, centered[index][10:0]};
    assign div_numerator    = centered_for_div <<< 13;
    assign div_start        = (state == START_DIV);

    LayerNorm_Divider u_divider (
        .clk         (clk),
        .reset       (reset),
        .start       (div_start),
        .numerator   (div_numerator),
        .denominator (sqrt_result),
        .quotient    (div_quotient),
        .done        (div_done)
    );

    wire signed [6:0] affine_n;
    wire signed [7:0] affine_gamma;
    wire signed [14:0] affine_product;
    logic signed [14:0] affine_product_reg;
    wire signed [14:0] affine_scaled;
    wire signed [14:0] affine_beta;
    wire signed [14:0] affine_sum;

    assign affine_n       = normalized[index];
    assign affine_gamma   = gamma_reg[index];
    assign affine_product = affine_n * affine_gamma;

    // The registered product separates multiply from bias and saturation.
    assign affine_scaled = affine_product_reg >>> 4;
    assign affine_beta   = {{7{beta_reg[index][7]}}, beta_reg[index]};
    assign affine_sum    = affine_scaled + affine_beta;

    always_ff @(posedge clk) begin
        if (reset) begin
            state              <= IDLE;
            index              <= 2'd0;
            row_sum            <= 32'sd0;
            square_sum         <= 20'd0;
            square_reg         <= 20'd0;
            sqrt_radicand      <= 64'd0;
            affine_product_reg <= 15'sd0;

            for (int i = 0; i < 4; i++) begin
                input_reg[i]  <= 8'sd0;
                gamma_reg[i]  <= 8'sd0;
                beta_reg[i]   <= 8'sd0;
                output_reg[i] <= 8'sd0;
                centered[i]   <= 32'sd0;
                normalized[i] <= 7'sd0;
            end
        end else begin
            case (state)
                IDLE: begin
                    if (start) begin
                        for (int i = 0; i < 4; i++) begin
                            input_reg[i] <= row_in[i];
                            gamma_reg[i] <= gamma[i];
                            beta_reg[i]  <= beta[i];
                        end
                        state <= SUM_INPUTS;
                    end
                end

                SUM_INPUTS: begin
                    row_sum <= input_extended[0] + input_extended[1]
                             + input_extended[2] + input_extended[3];
                    state <= CENTER;
                end

                CENTER: begin
                    for (int i = 0; i < 4; i++) begin
                        centered[i] <= (input_extended[i] <<< 2) - row_sum;
                    end
                    state <= CLEAR_SQUARE_SUM;
                end

                CLEAR_SQUARE_SUM: begin
                    square_sum <= 20'd0;
                    index      <= 2'd0;
                    state      <= COMPUTE_SQUARE;
                end

                COMPUTE_SQUARE: begin
                    // The nonnegative square fits in 20 bits.
                    square_reg <= centered_square[19:0];
                    state      <= ACCUM_SQUARES;
                end

                ACCUM_SQUARES: begin
                    square_sum <= square_sum + square_reg;

                    if (index == 2'd3) begin
                        state <= PREPARE_SQRT;
                    end else begin
                        index <= index + 2'd1;
                        state <= COMPUTE_SQUARE;
                    end
                end

                PREPARE_SQRT: begin
                    // The maximum square sum plus one fits in 20 bits.
                    sqrt_radicand <= {28'd0, (square_sum + 20'd1), 16'd0};
                    state <= START_SQRT;
                end

                START_SQRT: begin
                    state <= WAIT_SQRT;
                end

                WAIT_SQRT: begin
                    if (sqrt_done) begin
                        index <= 2'd0;
                        state <= START_DIV;
                    end
                end

                START_DIV: begin
                    state <= WAIT_DIV;
                end

                WAIT_DIV: begin
                    if (div_done) begin
                        normalized[index] <= div_quotient[6:0];

                        if (index == 2'd3) begin
                            index <= 2'd0;
                            state <= AFFINE_MULT;
                        end else begin
                            index <= index + 2'd1;
                            state <= START_DIV;
                        end
                    end
                end

                AFFINE_MULT: begin
                    affine_product_reg <= affine_product;
                    state <= AFFINE_STORE;
                end

                AFFINE_STORE: begin
                    if (affine_sum > 15'sd127)
                        output_reg[index] <= 8'sh7f;
                    else if (affine_sum < -15'sd128)
                        output_reg[index] <= 8'sh80;
                    else
                        output_reg[index] <= affine_sum[7:0];

                    // Advance only after using this feature's beta.
                    if (index == 2'd3) begin
                        index <= 2'd0;
                        state <= DONE;
                    end else begin
                        index <= index + 2'd1;
                        state <= AFFINE_MULT;
                    end
                end

                DONE:    state <= IDLE;
                default: state <= IDLE;
            endcase
        end
    end

endmodule