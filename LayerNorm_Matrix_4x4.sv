`timescale 1ns/1ps

module LayerNorm_Matrix_4x4 (
    input wire clk,
    input wire reset,
    input wire start,

    // Real value = stored integer / 16.
    input wire signed [7:0] R8 [0:3][0:3],

    // Shared feature parameters for all four rows.
    input wire signed [7:0] gamma [0:3],
    input wire signed [7:0] beta  [0:3],

    output wire signed [7:0] N8 [0:3][0:3],

    output logic busy,
    output logic done
);

    typedef enum logic [2:0]{
        IDLE,
        START_ROW,
        WAIT_ROW,
        STORE_ROW,
        DONE
    } state_t;

    state_t state;

    logic signed [7:0] residual_reg [0:3][0:3];

    logic signed [7:0] gamma_reg [0:3];
    logic signed [7:0] beta_reg  [0:3];

    logic signed [7:0] normalized_reg [0:3][0:3];

    // Selects which row is being processed.
    logic [1:0] row_index;

    wire signed [7:0] selected_row [0:3];
    wire signed [7:0] normalized_row [0:3];

    logic row_start;
    wire row_busy;
    wire row_done;

    generate
        for (genvar col = 0; col < 4; col++) begin : g_row_inputs
            assign selected_row[col] = residual_reg[row_index][col];
        end
    endgenerate

    generate 
        for (genvar row = 0; row < 4; row++) begin : g_output_rows
            for (genvar col = 0; col < 4; col++) begin : g_output_cols
                assign N8[row][col] = normalized_reg[row][col];
            end
        end
    endgenerate

    LayerNorm_Row_4 u_row_norm (
        .clk(clk),
        .reset(reset),
        .start(row_start),

        .row_in(selected_row),
        .gamma(gamma_reg),
        .beta(beta_reg),

        .row_out(normalized_row),

        .busy(row_busy),
        .done(row_done)
    );

    always_comb begin
        row_start = (state == START_ROW);
        busy = (state != IDLE);
        done = (state == DONE);
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            row_index <= 2'd0;

            for (int row = 0; row < 4; row++) begin
                for (int col = 0; col < 4; col++) begin
                    residual_reg[row][col] <= 8'sd0;
                    normalized_reg[row][col] <= 8'sd0;
                end
            end

            for (int i = 0; i < 4; i++) begin
                gamma_reg[i] <= 8'sd0;
                beta_reg[i] <= 8'sd0;
            end
        end
        else begin
            case (state)

                IDLE: begin
                    if (start) begin

                        // Capture the entire matrix.
                        for (int row = 0; row < 4; row++) begin
                            for (int col = 0; col < 4; col++) begin
                                residual_reg[row][col] <= R8[row][col];
                            end
                        end

                        // Capture parameters for this request.
                        for (int i = 0; i < 4; i++) begin
                            gamma_reg[i] <= gamma[i];
                            beta_reg[i] <= beta[i];
                        end

                        row_index <= 2'd0;
                        state <= START_ROW;
                    end
                end

                START_ROW: begin
                    state <= WAIT_ROW;
                end

                WAIT_ROW: begin
                    if (row_done)
                        state <= STORE_ROW;
                end

                STORE_ROW: begin
                    for (int col = 0; col < 4; col++) begin
                        normalized_reg[row_index][col] <=
                            normalized_row[col];
                    end

                    if (row_index == 2'd3) begin
                        state <= DONE;
                    end
                    else begin
                        row_index <= row_index + 2'd1;
                        state <= START_ROW;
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