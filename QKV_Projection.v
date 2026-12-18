`timescale 1ns/1ps
// MAC Unit
module MAC_Unit(
  input clk,
  input enable,
  input reset,
  input clear,
  input signed [7:0] A,
  input signed [7:0] B,

  
  output signed [31:0] result);
  
  reg signed [31:0] accumulator;
  wire signed [15:0] product;
  
  assign product = A * B;
  
  always @(posedge clk) begin
    if (reset) begin
      accumulator <= 32'b0;
    end
    else if (clear) begin
      accumulator <= 32'b0;
    end
    else if (enable) begin
      accumulator <= product + accumulator;
    end
  end
  
  assign result = accumulator;
endmodule

// Dot Product
module Dot_Product_4(
  input clk,
  input reset,
  input start,

  input signed [7:0] A0,
  input signed [7:0] A1,
  input signed [7:0] A2,
  input signed [7:0] A3,

  input signed [7:0] B0,
  input signed [7:0] B1,
  input signed [7:0] B2,
  input signed [7:0] B3,

  output signed [31:0] result,
  output done
);

  // Counter
  reg [1:0] counter;

  // FSM states
  reg [1:0] state;

  parameter IDLE  = 2'd0;
  parameter CLEAR = 2'd1;
  parameter RUN   = 2'd2;
  parameter DONE  = 2'd3;

  // Selected MAC inputs
  reg signed [7:0] mac_A;
  reg signed [7:0] mac_B;

  // MAC result
  wire signed [31:0] mac_result;

  // MAC control signals
  wire mac_enable;
  wire mac_clear;


  // MAC is enabled only during RUN
  assign mac_enable = (state == RUN);

  // MAC is cleared only during CLEAR
  assign mac_clear = (state == CLEAR);

  // done is high during DONE state
  assign done = (state == DONE);


  // Select input pair
  always @(*) begin

    case(counter)

      2'd0: begin
        mac_A = A0;
        mac_B = B0;
      end

      2'd1: begin
        mac_A = A1;
        mac_B = B1;
      end

      2'd2: begin
        mac_A = A2;
        mac_B = B2;
      end

      2'd3: begin
        mac_A = A3;
        mac_B = B3;
      end

      default: begin
        mac_A = 0;
        mac_B = 0;
      end
      
    endcase
  end

  // MAC
  MAC_Unit mac1(
    .clk(clk),
    .enable(mac_enable),
    .reset(reset),
    .clear(mac_clear),
    .A(mac_A),
    .B(mac_B),
    .result(mac_result)
  );

  // FSM control logic
  always @(posedge clk) begin

    if (reset) begin
      state <= IDLE;
      counter <= 0;
    end

    else begin

      case(state)

        // Wait for start signal
        IDLE: begin
          counter <= 0;
          if (start)
            state <= CLEAR;
        end

        // Clear previous accumulator
        CLEAR: begin
          counter <= 0;
          state <= RUN;
        end

        // Calculate four products
        RUN: begin
          if (counter < 3) begin
            counter <= counter + 1;
          end
          else begin
            state <= DONE;
          end
        end

        // Result is ready
        DONE: begin
          state <= IDLE;
        end

        default: begin
          state <= IDLE;
          counter <= 0;
        end
      endcase
    end
  end

  assign result = mac_result;

endmodule

module Matrix_Mult_2x2(
  input clk,
  input reset,
  input start,
  
  input signed [7:0] A00,
  input signed [7:0] A01,
  input signed [7:0] A10,
  input signed [7:0] A11,
  
  input signed [7:0] B00,
  input signed [7:0] B01,
  input signed [7:0] B10,
  input signed [7:0] B11,
  
  output signed [31:0] C00,
  output signed [31:0] C01,
  output signed [31:0] C10,
  output signed [31:0] C11,
  
  output done
);
  
  reg signed [31:0] C00_reg;
  reg signed [31:0] C01_reg;
  reg signed [31:0] C10_reg;
  reg signed [31:0] C11_reg;
  
  assign C00 = C00_reg;
  assign C01 = C01_reg;
  assign C10 = C10_reg;
  assign C11 = C11_reg;
  
  reg [3:0] state;
  
  parameter IDLE = 4'd0;

  parameter START_C00 = 4'd1;
  parameter WAIT_C00 = 4'd2;

  parameter START_C01 = 4'd3;
  parameter WAIT_C01 = 4'd4;

  parameter START_C10 = 4'd5;
  parameter WAIT_C10 = 4'd6;
  
  parameter START_C11 = 4'd7;
  parameter WAIT_C11 = 4'd8;
  
  parameter DONE = 4'd9;
  
  reg dot_start;

  reg signed [7:0] dot_A0;
  reg signed [7:0] dot_A1;
  reg signed [7:0] dot_A2;
  reg signed [7:0] dot_A3;

  reg signed [7:0] dot_B0;
  reg signed [7:0] dot_B1;
  reg signed [7:0] dot_B2;
  reg signed [7:0] dot_B3;

  wire signed [31:0] dot_result;
  wire dot_done;

  Dot_Product_4 dp1(
    .clk(clk),
    .reset(reset),
    .start(dot_start),

    .A0(dot_A0),
    .A1(dot_A1),
    .A2(dot_A2),
    .A3(dot_A3),

    .B0(dot_B0),
    .B1(dot_B1),
    .B2(dot_B2),
    .B3(dot_B3),

    .result(dot_result),
    .done(dot_done)
  );

  always @(*) begin
    // Default values
    dot_A0 = 0;
    dot_A1 = 0;
    dot_A2 = 0;
    dot_A3 = 0;

    dot_B0 = 0;
    dot_B1 = 0;
    dot_B2 = 0;
    dot_B3 = 0;

    case (state)
        // C00
        START_C00, WAIT_C00: begin
            dot_A0 = A00;
            dot_A1 = A01;

            dot_B0 = B00;
            dot_B1 = B10;
        end

        // C01
        START_C01, WAIT_C01: begin
            dot_A0 = A00;
            dot_A1 = A01;

            dot_B0 = B01;
            dot_B1 = B11;
        end

        // C10
        START_C10, WAIT_C10: begin
            dot_A0 = A10;
            dot_A1 = A11;

            dot_B0 = B00;
            dot_B1 = B10;
        end

        // C11
        START_C11, WAIT_C11: begin
            dot_A0 = A10;
            dot_A1 = A11;

            dot_B0 = B01;
            dot_B1 = B11;
        end
    endcase
  end

  always @(*) begin

    dot_start = 0;

    case (state)

        START_C00:
            dot_start = 1;
        
        START_C01:
            dot_start = 1;

        START_C10:
            dot_start = 1;

        START_C11:
            dot_start = 1;
    endcase
  end

  always @(posedge clk) begin

    if (reset) begin

        state <= IDLE;

        C00_reg <= 0;
        C01_reg <= 0;
        C10_reg <= 0;
        C11_reg <= 0;
    end

    else begin
        case (state)
            IDLE: begin
                if (start)
                    state <= START_C00;
            end

            START_C00: begin
                state <= WAIT_C00;
            end

            WAIT_C00: begin
                if (dot_done) begin
                    C00_reg <= dot_result;
                    state <= START_C01;
                end
            end

            START_C01: begin
                state <= WAIT_C01;
            end

            WAIT_C01: begin
                if (dot_done) begin
                    C01_reg <= dot_result;
                    state <= START_C10;
                end
            end

            START_C10: begin
                state <= WAIT_C10;
            end

            WAIT_C10: begin
                if (dot_done) begin
                    C10_reg <= dot_result;
                    state <= START_C11;
                end
            end

            START_C11: begin
                state <= WAIT_C11;
            end

            WAIT_C11: begin
                if (dot_done) begin
                    C11_reg <= dot_result;
                    state <= DONE;
                end
            end

            DONE: begin
                state <= IDLE;
            end
        endcase
    end
  end

  assign done = (state == DONE);
endmodule

module Matrix_Mult_4x4(
  // Control
  input clk,
  input reset,
  input start,

  // Matrix A
  input signed [7:0] A00,
  input signed [7:0] A01,
  input signed [7:0] A02,
  input signed [7:0] A03,

  input signed [7:0] A10,
  input signed [7:0] A11,
  input signed [7:0] A12,
  input signed [7:0] A13,

  input signed [7:0] A20,
  input signed [7:0] A21,
  input signed [7:0] A22,
  input signed [7:0] A23,

  input signed [7:0] A30,
  input signed [7:0] A31,
  input signed [7:0] A32,
  input signed [7:0] A33,

  // Matrix B
  input signed [7:0] B00,
  input signed [7:0] B01,
  input signed [7:0] B02,
  input signed [7:0] B03,

  input signed [7:0] B10,
  input signed [7:0] B11,
  input signed [7:0] B12,
  input signed [7:0] B13,

  input signed [7:0] B20,
  input signed [7:0] B21,
  input signed [7:0] B22,
  input signed [7:0] B23,

  input signed [7:0] B30,
  input signed [7:0] B31,
  input signed [7:0] B32,
  input signed [7:0] B33,

  // Matrix C
  output signed [31:0] C00,
  output signed [31:0] C01,
  output signed [31:0] C02,
  output signed [31:0] C03,

  output signed [31:0] C10,
  output signed [31:0] C11,
  output signed [31:0] C12,
  output signed [31:0] C13,

  output signed [31:0] C20,
  output signed [31:0] C21,
  output signed [31:0] C22,
  output signed [31:0] C23,

  output signed [31:0] C30,
  output signed [31:0] C31,
  output signed [31:0] C32,
  output signed [31:0] C33,

  output done
);

  reg signed [31:0] C00_reg;
  reg signed [31:0] C01_reg;
  reg signed [31:0] C02_reg;
  reg signed [31:0] C03_reg;

  reg signed [31:0] C10_reg;
  reg signed [31:0] C11_reg;
  reg signed [31:0] C12_reg;
  reg signed [31:0] C13_reg;

  reg signed [31:0] C20_reg;
  reg signed [31:0] C21_reg;
  reg signed [31:0] C22_reg;
  reg signed [31:0] C23_reg;

  reg signed [31:0] C30_reg;
  reg signed [31:0] C31_reg;
  reg signed [31:0] C32_reg;
  reg signed [31:0] C33_reg;

  assign C00 = C00_reg;
  assign C01 = C01_reg;
  assign C02 = C02_reg;
  assign C03 = C03_reg;

  assign C10 = C10_reg;
  assign C11 = C11_reg;
  assign C12 = C12_reg;
  assign C13 = C13_reg;

  assign C20 = C20_reg;
  assign C21 = C21_reg;
  assign C22 = C22_reg;
  assign C23 = C23_reg;

  assign C30 = C30_reg;
  assign C31 = C31_reg;
  assign C32 = C32_reg;
  assign C33 = C33_reg;

  reg [1:0] row;
  reg [1:0] column;

  reg [2:0] state;

  parameter IDLE = 3'd0;
  parameter START_DOT = 3'd1;
  parameter WAIT_DOT = 3'd2;
  parameter STORE = 3'd3;
  parameter DONE = 3'd4;

  reg signed [7:0] dot_A0;
  reg signed [7:0] dot_A1;
  reg signed [7:0] dot_A2;
  reg signed [7:0] dot_A3;

  reg signed [7:0] dot_B0;
  reg signed [7:0] dot_B1;
  reg signed [7:0] dot_B2;
  reg signed [7:0] dot_B3;

  wire signed [31:0] dot_result;
  wire dot_done;

  wire dot_start;

  Dot_Product_4 dp1(
    .clk(clk),
    .reset(reset),
    .start(dot_start),

    .A0(dot_A0),
    .A1(dot_A1),
    .A2(dot_A2),
    .A3(dot_A3),

    .B0(dot_B0),
    .B1(dot_B1),
    .B2(dot_B2),
    .B3(dot_B3),

    .result(dot_result),
    .done(dot_done)
);

  always @(*) begin

    dot_A0 = 0;
    dot_A1 = 0;
    dot_A2 = 0;
    dot_A3 = 0;

    case(row)

        2'd0: begin
            dot_A0 = A00;
            dot_A1 = A01;
            dot_A2 = A02;
            dot_A3 = A03;
        end

        2'd1: begin
            dot_A0 = A10;
            dot_A1 = A11;
            dot_A2 = A12;
            dot_A3 = A13;
        end

        2'd2: begin
            dot_A0 = A20;
            dot_A1 = A21;
            dot_A2 = A22;
            dot_A3 = A23;
        end

        2'd3: begin
            dot_A0 = A30;
            dot_A1 = A31;
            dot_A2 = A32;
            dot_A3 = A33;
        end

    endcase
  end

  always @(*) begin

    dot_B0 = 0;
    dot_B1 = 0;
    dot_B2 = 0;
    dot_B3 = 0;

    case(column)

        2'd0: begin
            dot_B0 = B00;
            dot_B1 = B10;
            dot_B2 = B20;
            dot_B3 = B30;
        end

        2'd1: begin
            dot_B0 = B01;
            dot_B1 = B11;
            dot_B2 = B21;
            dot_B3 = B31;
        end

        2'd2: begin
            dot_B0 = B02;
            dot_B1 = B12;
            dot_B2 = B22;
            dot_B3 = B32;
        end

        2'd3: begin
            dot_B0 = B03;
            dot_B1 = B13;
            dot_B2 = B23;
            dot_B3 = B33;
        end
    endcase
  end

  assign dot_start = (state == START_DOT);

  always @(posedge clk) begin

    // =====================================================
    // RESET
    // =====================================================
    if (reset) begin

        state <= IDLE;

        row <= 0;
        column <= 0;

        C00_reg <= 0;
        C01_reg <= 0;
        C02_reg <= 0;
        C03_reg <= 0;

        C10_reg <= 0;
        C11_reg <= 0;
        C12_reg <= 0;
        C13_reg <= 0;

        C20_reg <= 0;
        C21_reg <= 0;
        C22_reg <= 0;
        C23_reg <= 0;

        C30_reg <= 0;
        C31_reg <= 0;
        C32_reg <= 0;
        C33_reg <= 0;

    end

    else begin

        case (state)

            // =================================================
            // IDLE
            // =================================================
            IDLE: begin

                row <= 0;
                column <= 0;

                if (start)
                    state <= START_DOT;

            end


            // =================================================
            // START DOT PRODUCT
            // =================================================
            START_DOT: begin

                state <= WAIT_DOT;

            end


            // =================================================
            // WAIT FOR DOT PRODUCT
            // =================================================
            WAIT_DOT: begin

                if (dot_done)
                    state <= STORE;

            end


            // =================================================
            // STORE RESULT
            // =================================================
            STORE: begin

                // ---------------------------------------------
                // Store dot_result into correct C element
                // ---------------------------------------------

                case (row)

                    2'd0: begin

                        case (column)

                            2'd0:
                                C00_reg <= dot_result;

                            2'd1:
                                C01_reg <= dot_result;

                            2'd2:
                                C02_reg <= dot_result;

                            2'd3:
                                C03_reg <= dot_result;

                        endcase

                    end


                    2'd1: begin

                        case (column)

                            2'd0:
                                C10_reg <= dot_result;

                            2'd1:
                                C11_reg <= dot_result;

                            2'd2:
                                C12_reg <= dot_result;

                            2'd3:
                                C13_reg <= dot_result;

                        endcase

                    end


                    2'd2: begin

                        case (column)

                            2'd0:
                                C20_reg <= dot_result;

                            2'd1:
                                C21_reg <= dot_result;

                            2'd2:
                                C22_reg <= dot_result;

                            2'd3:
                                C23_reg <= dot_result;

                        endcase

                    end


                    2'd3: begin

                        case (column)

                            2'd0:
                                C30_reg <= dot_result;

                            2'd1:
                                C31_reg <= dot_result;

                            2'd2:
                                C32_reg <= dot_result;

                            2'd3:
                                C33_reg <= dot_result;

                        endcase

                    end

                endcase


                // ---------------------------------------------
                // Decide what element should be calculated next
                // ---------------------------------------------

                if ((row == 3) && (column == 3)) begin

                    // C33 was the final result
                    state <= DONE;

                end

                else if (column < 3) begin

                    // Move to next column
                    column <= column + 1;

                    state <= START_DOT;

                end

                else begin

                    // Finished current row
                    // Move to next row and return to column 0

                    column <= 0;
                    row <= row + 1;

                    state <= START_DOT;

                end

            end


            // =================================================
            // DONE
            // =================================================
            DONE: begin

                state <= IDLE;

            end


            // =================================================
            // SAFETY
            // =================================================
            default: begin

                state <= IDLE;
                row <= 0;
                column <= 0;

            end

        endcase

    end

  end

  assign C00 = C00_reg;
  assign C01 = C01_reg;
  assign C02 = C02_reg;
  assign C03 = C03_reg;

  assign C10 = C10_reg;
  assign C11 = C11_reg;
  assign C12 = C12_reg;
  assign C13 = C13_reg;

  assign C20 = C20_reg;
  assign C21 = C21_reg;
  assign C22 = C22_reg;
  assign C23 = C23_reg;

  assign C30 = C30_reg;
  assign C31 = C31_reg;
  assign C32 = C32_reg;
  assign C33 = C33_reg;

  assign done = (state == DONE);

endmodule

module QKV_Projection_4x4 (
    input clk,
    input reset,
    input start,

    input signed [7:0] X00, X01, X02, X03,
    input signed [7:0] X10, X11, X12, X13,
    input signed [7:0] X20, X21, X22, X23,
    input signed [7:0] X30, X31, X32, X33,

    input signed [7:0] WQ00, WQ01, WQ02, WQ03,
    input signed [7:0] WQ10, WQ11, WQ12, WQ13,
    input signed [7:0] WQ20, WQ21, WQ22, WQ23,
    input signed [7:0] WQ30, WQ31, WQ32, WQ33,

    input signed [7:0] WK00, WK01, WK02, WK03,
    input signed [7:0] WK10, WK11, WK12, WK13,
    input signed [7:0] WK20, WK21, WK22, WK23,
    input signed [7:0] WK30, WK31, WK32, WK33,

    input signed [7:0] WV00, WV01, WV02, WV03,
    input signed [7:0] WV10, WV11, WV12, WV13,
    input signed [7:0] WV20, WV21, WV22, WV23,
    input signed [7:0] WV30, WV31, WV32, WV33,

    output signed [31:0] Q00, Q01, Q02, Q03,
    output signed [31:0] Q10, Q11, Q12, Q13,
    output signed [31:0] Q20, Q21, Q22, Q23,
    output signed [31:0] Q30, Q31, Q32, Q33,

    output signed [31:0] K00, K01, K02, K03,
    output signed [31:0] K10, K11, K12, K13,
    output signed [31:0] K20, K21, K22, K23,
    output signed [31:0] K30, K31, K32, K33,

    output signed [31:0] V00, V01, V02, V03,
    output signed [31:0] V10, V11, V12, V13,
    output signed [31:0] V20, V21, V22, V23,
    output signed [31:0] V30, V31, V32, V33,

    output done
);

    parameter IDLE    = 4'd0;
    parameter START_Q = 4'd1;
    parameter WAIT_Q  = 4'd2;
    parameter STORE_Q = 4'd3;
    parameter START_K = 4'd4;
    parameter WAIT_K  = 4'd5;
    parameter STORE_K = 4'd6;
    parameter START_V = 4'd7;
    parameter WAIT_V  = 4'd8;
    parameter STORE_V = 4'd9;
    parameter DONE    = 4'd10;

    localparam LOAD_Q = 4'd11;
    localparam LOAD_K = 4'd12;
    localparam LOAD_V = 4'd13;

    reg [3:0] state;

    // Sixteen 8-bit weights in row-major order, with B00 in the top byte.
    reg [127:0] selected_weights;

    reg signed [31:0] Q00_reg, Q01_reg, Q02_reg, Q03_reg;
    reg signed [31:0] Q10_reg, Q11_reg, Q12_reg, Q13_reg;
    reg signed [31:0] Q20_reg, Q21_reg, Q22_reg, Q23_reg;
    reg signed [31:0] Q30_reg, Q31_reg, Q32_reg, Q33_reg;

    reg signed [31:0] K00_reg, K01_reg, K02_reg, K03_reg;
    reg signed [31:0] K10_reg, K11_reg, K12_reg, K13_reg;
    reg signed [31:0] K20_reg, K21_reg, K22_reg, K23_reg;
    reg signed [31:0] K30_reg, K31_reg, K32_reg, K33_reg;

    reg signed [31:0] V00_reg, V01_reg, V02_reg, V03_reg;
    reg signed [31:0] V10_reg, V11_reg, V12_reg, V13_reg;
    reg signed [31:0] V20_reg, V21_reg, V22_reg, V23_reg;
    reg signed [31:0] V30_reg, V31_reg, V32_reg, V33_reg;

    assign {Q00, Q01, Q02, Q03} = {Q00_reg, Q01_reg, Q02_reg, Q03_reg};
    assign {Q10, Q11, Q12, Q13} = {Q10_reg, Q11_reg, Q12_reg, Q13_reg};
    assign {Q20, Q21, Q22, Q23} = {Q20_reg, Q21_reg, Q22_reg, Q23_reg};
    assign {Q30, Q31, Q32, Q33} = {Q30_reg, Q31_reg, Q32_reg, Q33_reg};

    assign {K00, K01, K02, K03} = {K00_reg, K01_reg, K02_reg, K03_reg};
    assign {K10, K11, K12, K13} = {K10_reg, K11_reg, K12_reg, K13_reg};
    assign {K20, K21, K22, K23} = {K20_reg, K21_reg, K22_reg, K23_reg};
    assign {K30, K31, K32, K33} = {K30_reg, K31_reg, K32_reg, K33_reg};

    assign {V00, V01, V02, V03} = {V00_reg, V01_reg, V02_reg, V03_reg};
    assign {V10, V11, V12, V13} = {V10_reg, V11_reg, V12_reg, V13_reg};
    assign {V20, V21, V22, V23} = {V20_reg, V21_reg, V22_reg, V23_reg};
    assign {V30, V31, V32, V33} = {V30_reg, V31_reg, V32_reg, V33_reg};

    wire signed [31:0] mult_C00, mult_C01, mult_C02, mult_C03;
    wire signed [31:0] mult_C10, mult_C11, mult_C12, mult_C13;
    wire signed [31:0] mult_C20, mult_C21, mult_C22, mult_C23;
    wire signed [31:0] mult_C30, mult_C31, mult_C32, mult_C33;

    wire mult_start;
    wire mult_done;

    assign mult_start = (state == START_Q) ||
                        (state == START_K) ||
                        (state == START_V);
    assign done = (state == DONE);

    Matrix_Mult_4x4 matrix_unit (
        .clk(clk),
        .reset(reset),
        .start(mult_start),

        // Matrix A is X.
        .A00(X00), .A01(X01), .A02(X02), .A03(X03),
        .A10(X10), .A11(X11), .A12(X12), .A13(X13),
        .A20(X20), .A21(X21), .A22(X22), .A23(X23),
        .A30(X30), .A31(X31), .A32(X32), .A33(X33),

        // Matrix B comes from the registered weight bank.
        .B00(selected_weights[127:120]), .B01(selected_weights[119:112]),
        .B02(selected_weights[111:104]), .B03(selected_weights[103:96]),

        .B10(selected_weights[95:88]), .B11(selected_weights[87:80]),
        .B12(selected_weights[79:72]), .B13(selected_weights[71:64]),

        .B20(selected_weights[63:56]), .B21(selected_weights[55:48]),
        .B22(selected_weights[47:40]), .B23(selected_weights[39:32]),

        .B30(selected_weights[31:24]), .B31(selected_weights[23:16]),
        .B32(selected_weights[15:8]),  .B33(selected_weights[7:0]),

        .C00(mult_C00), .C01(mult_C01), .C02(mult_C02), .C03(mult_C03),
        .C10(mult_C10), .C11(mult_C11), .C12(mult_C12), .C13(mult_C13),
        .C20(mult_C20), .C21(mult_C21), .C22(mult_C22), .C23(mult_C23),
        .C30(mult_C30), .C31(mult_C31), .C32(mult_C32), .C33(mult_C33),

        .done(mult_done)
    );

    always @(posedge clk) begin
        if (reset) begin
            state            <= IDLE;
            selected_weights <= 128'd0;

            {Q00_reg, Q01_reg, Q02_reg, Q03_reg} <= 128'd0;
            {Q10_reg, Q11_reg, Q12_reg, Q13_reg} <= 128'd0;
            {Q20_reg, Q21_reg, Q22_reg, Q23_reg} <= 128'd0;
            {Q30_reg, Q31_reg, Q32_reg, Q33_reg} <= 128'd0;

            {K00_reg, K01_reg, K02_reg, K03_reg} <= 128'd0;
            {K10_reg, K11_reg, K12_reg, K13_reg} <= 128'd0;
            {K20_reg, K21_reg, K22_reg, K23_reg} <= 128'd0;
            {K30_reg, K31_reg, K32_reg, K33_reg} <= 128'd0;

            {V00_reg, V01_reg, V02_reg, V03_reg} <= 128'd0;
            {V10_reg, V11_reg, V12_reg, V13_reg} <= 128'd0;
            {V20_reg, V21_reg, V22_reg, V23_reg} <= 128'd0;
            {V30_reg, V31_reg, V32_reg, V33_reg} <= 128'd0;
        end else begin
            case (state)
                IDLE: begin
                    if (start)
                        state <= LOAD_Q;
                end

                LOAD_Q: begin
                    selected_weights <= {
                        WQ00, WQ01, WQ02, WQ03,
                        WQ10, WQ11, WQ12, WQ13,
                        WQ20, WQ21, WQ22, WQ23,
                        WQ30, WQ31, WQ32, WQ33
                    };
                    state <= START_Q;
                end

                START_Q: state <= WAIT_Q;

                WAIT_Q: begin
                    if (mult_done)
                        state <= STORE_Q;
                end

                STORE_Q: begin
                    {Q00_reg, Q01_reg, Q02_reg, Q03_reg}
                        <= {mult_C00, mult_C01, mult_C02, mult_C03};
                    {Q10_reg, Q11_reg, Q12_reg, Q13_reg}
                        <= {mult_C10, mult_C11, mult_C12, mult_C13};
                    {Q20_reg, Q21_reg, Q22_reg, Q23_reg}
                        <= {mult_C20, mult_C21, mult_C22, mult_C23};
                    {Q30_reg, Q31_reg, Q32_reg, Q33_reg}
                        <= {mult_C30, mult_C31, mult_C32, mult_C33};
                    state <= LOAD_K;
                end

                LOAD_K: begin
                    selected_weights <= {
                        WK00, WK01, WK02, WK03,
                        WK10, WK11, WK12, WK13,
                        WK20, WK21, WK22, WK23,
                        WK30, WK31, WK32, WK33
                    };
                    state <= START_K;
                end

                START_K: state <= WAIT_K;

                WAIT_K: begin
                    if (mult_done)
                        state <= STORE_K;
                end

                STORE_K: begin
                    {K00_reg, K01_reg, K02_reg, K03_reg}
                        <= {mult_C00, mult_C01, mult_C02, mult_C03};
                    {K10_reg, K11_reg, K12_reg, K13_reg}
                        <= {mult_C10, mult_C11, mult_C12, mult_C13};
                    {K20_reg, K21_reg, K22_reg, K23_reg}
                        <= {mult_C20, mult_C21, mult_C22, mult_C23};
                    {K30_reg, K31_reg, K32_reg, K33_reg}
                        <= {mult_C30, mult_C31, mult_C32, mult_C33};
                    state <= LOAD_V;
                end

                LOAD_V: begin
                    selected_weights <= {
                        WV00, WV01, WV02, WV03,
                        WV10, WV11, WV12, WV13,
                        WV20, WV21, WV22, WV23,
                        WV30, WV31, WV32, WV33
                    };
                    state <= START_V;
                end

                START_V: state <= WAIT_V;

                WAIT_V: begin
                    if (mult_done)
                        state <= STORE_V;
                end

                STORE_V: begin
                    {V00_reg, V01_reg, V02_reg, V03_reg}
                        <= {mult_C00, mult_C01, mult_C02, mult_C03};
                    {V10_reg, V11_reg, V12_reg, V13_reg}
                        <= {mult_C10, mult_C11, mult_C12, mult_C13};
                    {V20_reg, V21_reg, V22_reg, V23_reg}
                        <= {mult_C20, mult_C21, mult_C22, mult_C23};
                    {V30_reg, V31_reg, V32_reg, V33_reg}
                        <= {mult_C30, mult_C31, mult_C32, mult_C33};
                    state <= DONE;
                end

                DONE:    state <= IDLE;
                default: state <= IDLE;
            endcase
        end
    end

endmodule