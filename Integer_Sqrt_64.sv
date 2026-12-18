`timescale 1ns/1ps

module Integer_Sqrt_64 (
    input wire clk,
    input wire reset,
    input wire start,

    input wire [63:0] radicand,

    output logic [31:0] root,
    output logic busy,
    output logic done
);

    typedef enum logic [1:0] {
        IDLE,
        CALCULATE,
        DONE
    } state_t;

    state_t state;

    logic [63:0] rad_shift;
    logic [65:0] remainder;
    logic [31:0] partial_root;
    logic [5:0] count;

    wire [65:0] next_remainder;
    wire [65:0] trial;

    wire take_bit;
    wire [31:0] next_root;

    assign next_remainder = {remainder[63:0], rad_shift[63:62]};

    assign trial = {32'b0, partial_root, 2'b01};

    assign take_bit = (next_remainder >= trial);

    assign next_root = {partial_root[30:0], take_bit};

    always_comb begin
        busy = (state != IDLE);
        done = (state == DONE);
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;

            root <= 32'd0;
            rad_shift <= 64'd0;
            remainder <= 66'd0;
            partial_root <= 32'd0;
            count <= 6'd0;
        end
        else begin
            case (state)
            
            IDLE: begin
                if (start) begin
                    rad_shift <= radicand;
                    remainder <= 66'd0;
                    partial_root <= 32'd0;
                    count <= 6'd0;
                    state <= CALCULATE;
                end
            end

            CALCULATE: begin
                rad_shift <= rad_shift << 2;

                if (take_bit)
                    remainder <= next_remainder - trial;
                else
                    remainder <= next_remainder;

                partial_root <= next_root;

                if (count == 6'd31) begin
                    root <= next_root;
                    state <= DONE;
                end
                else begin
                    count <= count + 6'd1;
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
