`timescale 1ns/1ps

module LayerNorm_Divider (
    input  wire               clk,
    input  wire               reset,
    input  wire               start,

    input  wire signed [23:0] numerator,
    input  wire        [31:0] denominator,

    output logic signed [31:0] quotient,
    output wire                done
);

    typedef enum logic [1:0] {
        IDLE,
        DIVIDE,
        DONE
    } state_t;

    state_t state;

    logic [23:0] dividend_shift;
    logic [23:0] quotient_bits;
    logic [31:0] divisor_reg;
    logic [31:0] remainder_reg;
    logic        negative_reg;
    logic [4:0]  bit_count;

    wire [23:0] numerator_bits;
    wire [23:0] numerator_magnitude;
    assign numerator_bits = numerator;
    assign numerator_magnitude = numerator[23]
                               ? (~numerator_bits + 24'd1)
                               : numerator_bits;

    // Bring down the next dividend bit. The extra bit keeps
    // this comparison and subtraction from overflowing.
    wire [32:0] shifted_remainder;
    wire [32:0] extended_divisor;
    wire [32:0] next_remainder;
    wire        take_bit;
    wire [23:0] next_quotient_bits;
    wire signed [31:0] next_quotient_magnitude;

    assign shifted_remainder = {remainder_reg, dividend_shift[23]};
    assign extended_divisor  = {1'b0, divisor_reg};
    assign take_bit          = shifted_remainder >= extended_divisor;
    assign next_remainder    = take_bit
                             ? shifted_remainder - extended_divisor
                             : shifted_remainder;

    assign next_quotient_bits      = {quotient_bits[22:0], take_bit};
    assign next_quotient_magnitude = $signed({8'd0, next_quotient_bits});

    assign done = (state == DONE);

    always_ff @(posedge clk) begin
        if (reset) begin
            state          <= IDLE;
            dividend_shift <= 24'd0;
            quotient_bits  <= 24'd0;
            divisor_reg    <= 32'd0;
            remainder_reg  <= 32'd0;
            negative_reg   <= 1'b0;
            bit_count      <= 5'd0;
            quotient       <= 32'sd0;
        end else begin
            case (state)
                IDLE: begin
                    if (start) begin
                        if (denominator == 32'd0) begin
                            // Preserve the old LayerNorm zero-divisor behavior.
                            quotient <= 32'sd0;
                            state    <= DONE;
                        end else begin
                            dividend_shift <= numerator_magnitude;
                            quotient_bits  <= 24'd0;
                            divisor_reg    <= denominator;
                            remainder_reg  <= 32'd0;
                            negative_reg   <= numerator[23];
                            bit_count      <= 5'd0;
                            state          <= DIVIDE;
                        end
                    end
                end

                DIVIDE: begin
                    dividend_shift <= {dividend_shift[22:0], 1'b0};
                    remainder_reg  <= next_remainder[31:0];
                    quotient_bits  <= next_quotient_bits;

                    if (bit_count == 5'd23) begin
                        // Use next_quotient_bits so the last bit is included.
                        quotient <= negative_reg
                                  ? -next_quotient_magnitude
                                  :  next_quotient_magnitude;
                        state <= DONE;
                    end else begin
                        bit_count <= bit_count + 5'd1;
                    end
                end

                DONE: state <= IDLE;

                default: state <= IDLE;
            endcase
        end
    end

endmodule