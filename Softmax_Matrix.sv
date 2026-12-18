`timescale 1ns/1ps

module Softmax_Matrix_4x4 (
    input wire clk,
    input wire reset,
    input wire start,

    // Real logit = stored value / 256.
    input wire signed [31:0] logits [0:3][0:3],

    // Probability = stored weight / 256.
    output wire [15:0] attention_weights [0:3][0:3],

    output logic busy,
    output logic done
);

    // --------------------------------------------------
    // FSM states
    // --------------------------------------------------

    typedef enum logic [2:0] {
        IDLE,
        START_ROW,
        WAIT_ROW,
        STORE_ROW,
        DONE
    } state_t;

    state_t state;

    // --------------------------------------------------
    // Captured inputs and stored outputs
    // --------------------------------------------------

    logic signed [31:0] logits_reg [0:3][0:3];
    logic [15:0] weights_reg [0:3][0:3];

    logic [1:0] row_index;

    // --------------------------------------------------
    // Connections to the reusable row-softmax module
    // --------------------------------------------------

    wire signed [31:0] row_logits [0:3];
    wire [15:0] row_weights [0:3];

    logic row_start;
    wire row_busy;
    wire row_done;

    // Select the row currently being processed.
    generate
        for (genvar col = 0; col < 4; col++) begin : g_row_inputs
            assign row_logits[col] = logits_reg[row_index][col];
        end
    endgenerate

    // Connect stored results to the output matrix.
    generate
        for (genvar row = 0; row < 4; row++) begin : g_output_rows
            for (genvar col = 0; col < 4; col++) begin : g_output_cols
                assign attention_weights[row][col] =
                    weights_reg[row][col];
            end
        end
    endgenerate

    // --------------------------------------------------
    // One row-softmax instance, reused for four rows
    // --------------------------------------------------

    Softmax_Row_4 u_row_softmax (
        .clk(clk),
        .reset(reset),
        .start(row_start),

        .logits(row_logits),
        .weights(row_weights),

        .busy(row_busy),
        .done(row_done)
    );

    // --------------------------------------------------
    // Control outputs
    // --------------------------------------------------

    always_comb begin
        row_start = (state == START_ROW);

        busy = (state != IDLE);
        done = (state == DONE);
    end

    // --------------------------------------------------
    // Sequential control and storage
    // --------------------------------------------------

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            row_index <= 2'd0;

            for (int row = 0; row < 4; row++) begin
                for (int col = 0; col < 4; col++) begin
                    logits_reg[row][col] <= 32'sd0;
                    weights_reg[row][col] <= 16'd0;
                end
            end
        end
        else begin
            case (state)

                IDLE: begin
                    if (start) begin
                        // Capture all rows for this request.
                        for (int row = 0; row < 4; row++) begin
                            for (int col = 0; col < 4; col++) begin
                                logits_reg[row][col] <=
                                    logits[row][col];
                            end
                        end

                        row_index <= 2'd0;
                        state <= START_ROW;
                    end
                end

                START_ROW: begin
                    // row_start is high during this state.
                    // The child accepts it at this clock edge.
                    state <= WAIT_ROW;
                end

                WAIT_ROW: begin
                    if (row_done)
                        state <= STORE_ROW;
                end

                STORE_ROW: begin
                    // The child retains its completed outputs.
                    for (int col = 0; col < 4; col++) begin
                        weights_reg[row_index][col] <=
                            row_weights[col];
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
                    // One-cycle completion pulse.
                    state <= IDLE;
                end

                default: begin
                    state <= IDLE;
                    row_index <= 2'd0;
                end

            endcase
        end
    end

endmodule