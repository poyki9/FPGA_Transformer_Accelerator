`timescale 1ns/1ps

module requantizer #(
    parameter int unsigned SHIFT = 4
) (
    input  wire signed [31:0] data_in,
    output logic signed [7:0] data_out
);

    wire signed [31:0] shifted;

    assign shifted = $signed(data_in) >>> SHIFT;

    always_comb begin
        if ($signed(shifted) > 32'sd127)
            data_out = 8'sh7F;

        else if ($signed(shifted) < -32'sd128)
            data_out = 8'sh80;

        else
            data_out = shifted;
    end

endmodule