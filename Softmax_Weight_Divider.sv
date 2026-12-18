`timescale 1ns/1ps

module Softmax_Weight_Divider (
    input  wire        clk,
    input  wire        reset,
    input  wire        start,
    input  wire [15:0] exp_value,
    input  wire [17:0] exp_sum,
    output logic [8:0] weight,
    output wire        done
);
    typedef enum logic [1:0] {IDLE, DIVIDE, DONE} state_t;
    state_t state;

    logic [17:0] remainder_reg, denominator_reg;
    logic [7:0] quotient_reg;
    logic [2:0] bit_count;

    wire [17:0] exp_extended = {2'b0, exp_value};
    wire [18:0] doubled_remainder = {remainder_reg, 1'b0};
    // The top bit indicates borrow in this extended subtraction.
    wire [19:0] difference = {1'b0, doubled_remainder}
                           - {2'b0, denominator_reg};
    wire take_bit = !difference[19];
    wire [7:0] next_quotient = {quotient_reg[6:0], take_bit};

    assign done = (state == DONE);

    always_ff @(posedge clk) begin
        if (reset) begin
            state           <= IDLE;
            remainder_reg   <= 18'd0;
            denominator_reg <= 18'd0;
            quotient_reg    <= 8'd0;
            bit_count       <= 3'd0;
            weight          <= 9'd0;
        end else begin
            case (state)
                IDLE: begin
                    if (start) begin
                        if (exp_sum == 18'd0) begin
                            weight <= 9'd0;
                            state  <= DONE;
                        end else if (exp_extended == exp_sum) begin
                            weight <= 9'd256;
                            state  <= DONE;
                        end else begin
                            // The row sum includes exp_value, so it is
                            // strictly greater than exp_value in this branch.
                            remainder_reg   <= exp_extended;
                            denominator_reg <= exp_sum;
                            quotient_reg    <= 8'd0;
                            bit_count       <= 3'd0;
                            state           <= DIVIDE;
                        end
                    end
                end

                DIVIDE: begin
                    remainder_reg <= take_bit ? difference[17:0]
                                              : doubled_remainder[17:0];
                    quotient_reg <= next_quotient;

                    if (bit_count == 3'd7) begin
                        weight <= {1'b0, next_quotient};
                        state  <= DONE;
                    end else begin
                        bit_count <= bit_count + 3'd1;
                    end
                end

                DONE:    state <= IDLE;
                default: state <= IDLE;
            endcase
        end
    end
endmodule
