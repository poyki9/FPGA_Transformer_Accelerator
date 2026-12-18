`timescale 1ns/1ps

module Softmax_Row_4 (
    input wire clk,
    input wire reset,
    input wire start,

    input wire signed [31:0] logits [0:3],

    output wire [15:0] weights [0:3],

    output logic busy,
    output logic done
);

    // --------------------------------------------------
    // State machine
    // --------------------------------------------------

    typedef enum logic [3:0] {
        IDLE,
        FIND_MAX,
        SUBTRACT_MAX,
        LOOKUP_EXP,
        SUM_EXP,
        START_WEIGHT_DIV,
        WAIT_WEIGHT_DIV,
        DONE
    } state_t;

    state_t state;

    // --------------------------------------------------
    // Registers
    // --------------------------------------------------

    logic signed [31:0] logits_reg [0:3];
    logic signed [31:0] max_logit;

    // Extra bit prevents overflow during subtraction.
    logic signed [32:0] differences [0:3];

    logic [15:0] exp_values [0:3];
    logic [17:0] exp_sum;

    logic [15:0] weights_reg [0:3];

    logic [1:0] index;

    logic signed [31:0] max_candidate;

    wire       weight_div_start;
    wire       weight_div_done;
    wire [8:0] weight_div_result;

    // --------------------------------------------------
    // Output connections
    // --------------------------------------------------

    generate
        for (genvar i = 0; i < 4; i++) begin : g_outputs
            assign weights[i] = weights_reg[i];
        end
    endgenerate

    always_comb begin
        busy = (state != IDLE);
        done = (state == DONE);
    end

    // --------------------------------------------------
    // Find maximum of captured logits
    // --------------------------------------------------

    always_comb begin
        max_candidate = logits_reg[0];

        for (int i = 1; i < 4; i++) begin
            if (logits_reg[i] > max_candidate)
                max_candidate = logits_reg[i];
        end
    end

    // The row sum is held steady while one divider computes four weights.
    assign weight_div_start = (state == START_WEIGHT_DIV);

    Softmax_Weight_Divider u_weight_divider (
        .clk       (clk),
        .reset     (reset),
        .start     (weight_div_start),
        .exp_value (exp_values[index]),
        .exp_sum   (exp_sum),
        .weight    (weight_div_result),
        .done      (weight_div_done)
    );

    // --------------------------------------------------
    // Exponential lookup function
    //
    // difference represents real_value * 256.
    //
    // LUT[k] = round(32768 * exp(-k / 16)).
    //
    // Index selection:
    // k = floor((-difference) / 16).
    // This samples differences toward zero.
    // --------------------------------------------------

    function automatic logic [15:0] exp_lookup(
        input logic signed [32:0] difference
    );

        logic [32:0] magnitude;
        logic [7:0] address;

        begin
            magnitude = 33'd0;
            address = 8'd0;

            if (difference >= 33'sd0) begin
                exp_lookup = 16'd32768;
            end
            else if (difference < -33'sd2048) begin
                // Real difference is below -8.
                exp_lookup = 16'd0;
            end
            else begin
                // Range checked before narrowing address.
                magnitude = $unsigned(-difference);
                address = magnitude >> 4;

                case (address)
                    8'd0:   exp_lookup = 16'd32768;
                    8'd1:   exp_lookup = 16'd30783;
                    8'd2:   exp_lookup = 16'd28918;
                    8'd3:   exp_lookup = 16'd27166;
                    8'd4:   exp_lookup = 16'd25520;
                    8'd5:   exp_lookup = 16'd23974;
                    8'd6:   exp_lookup = 16'd22521;
                    8'd7:   exp_lookup = 16'd21157;
                    8'd8:   exp_lookup = 16'd19875;
                    8'd9:   exp_lookup = 16'd18671;
                    8'd10:  exp_lookup = 16'd17539;
                    8'd11:  exp_lookup = 16'd16477;
                    8'd12:  exp_lookup = 16'd15479;
                    8'd13:  exp_lookup = 16'd14541;
                    8'd14:  exp_lookup = 16'd13660;
                    8'd15:  exp_lookup = 16'd12832;
                    8'd16:  exp_lookup = 16'd12055;
                    8'd17:  exp_lookup = 16'd11324;
                    8'd18:  exp_lookup = 16'd10638;
                    8'd19:  exp_lookup = 16'd9994;
                    8'd20:  exp_lookup = 16'd9388;
                    8'd21:  exp_lookup = 16'd8819;
                    8'd22:  exp_lookup = 16'd8285;
                    8'd23:  exp_lookup = 16'd7783;
                    8'd24:  exp_lookup = 16'd7312;
                    8'd25:  exp_lookup = 16'd6869;
                    8'd26:  exp_lookup = 16'd6452;
                    8'd27:  exp_lookup = 16'd6061;
                    8'd28:  exp_lookup = 16'd5694;
                    8'd29:  exp_lookup = 16'd5349;
                    8'd30:  exp_lookup = 16'd5025;
                    8'd31:  exp_lookup = 16'd4721;
                    8'd32:  exp_lookup = 16'd4435;
                    8'd33:  exp_lookup = 16'd4166;
                    8'd34:  exp_lookup = 16'd3914;
                    8'd35:  exp_lookup = 16'd3676;
                    8'd36:  exp_lookup = 16'd3454;
                    8'd37:  exp_lookup = 16'd3244;
                    8'd38:  exp_lookup = 16'd3048;
                    8'd39:  exp_lookup = 16'd2863;
                    8'd40:  exp_lookup = 16'd2690;
                    8'd41:  exp_lookup = 16'd2527;
                    8'd42:  exp_lookup = 16'd2374;
                    8'd43:  exp_lookup = 16'd2230;
                    8'd44:  exp_lookup = 16'd2095;
                    8'd45:  exp_lookup = 16'd1968;
                    8'd46:  exp_lookup = 16'd1849;
                    8'd47:  exp_lookup = 16'd1737;
                    8'd48:  exp_lookup = 16'd1631;
                    8'd49:  exp_lookup = 16'd1533;
                    8'd50:  exp_lookup = 16'd1440;
                    8'd51:  exp_lookup = 16'd1352;
                    8'd52:  exp_lookup = 16'd1271;
                    8'd53:  exp_lookup = 16'd1194;
                    8'd54:  exp_lookup = 16'd1121;
                    8'd55:  exp_lookup = 16'd1053;
                    8'd56:  exp_lookup = 16'd990;
                    8'd57:  exp_lookup = 16'd930;
                    8'd58:  exp_lookup = 16'd873;
                    8'd59:  exp_lookup = 16'd820;
                    8'd60:  exp_lookup = 16'd771;
                    8'd61:  exp_lookup = 16'd724;
                    8'd62:  exp_lookup = 16'd680;
                    8'd63:  exp_lookup = 16'd639;
                    8'd64:  exp_lookup = 16'd600;
                    8'd65:  exp_lookup = 16'd564;
                    8'd66:  exp_lookup = 16'd530;
                    8'd67:  exp_lookup = 16'd498;
                    8'd68:  exp_lookup = 16'd467;
                    8'd69:  exp_lookup = 16'd439;
                    8'd70:  exp_lookup = 16'd412;
                    8'd71:  exp_lookup = 16'd387;
                    8'd72:  exp_lookup = 16'd364;
                    8'd73:  exp_lookup = 16'd342;
                    8'd74:  exp_lookup = 16'd321;
                    8'd75:  exp_lookup = 16'd302;
                    8'd76:  exp_lookup = 16'd283;
                    8'd77:  exp_lookup = 16'd266;
                    8'd78:  exp_lookup = 16'd250;
                    8'd79:  exp_lookup = 16'd235;
                    8'd80:  exp_lookup = 16'd221;
                    8'd81:  exp_lookup = 16'd207;
                    8'd82:  exp_lookup = 16'd195;
                    8'd83:  exp_lookup = 16'd183;
                    8'd84:  exp_lookup = 16'd172;
                    8'd85:  exp_lookup = 16'd162;
                    8'd86:  exp_lookup = 16'd152;
                    8'd87:  exp_lookup = 16'd143;
                    8'd88:  exp_lookup = 16'd134;
                    8'd89:  exp_lookup = 16'd126;
                    8'd90:  exp_lookup = 16'd118;
                    8'd91:  exp_lookup = 16'd111;
                    8'd92:  exp_lookup = 16'd104;
                    8'd93:  exp_lookup = 16'd98;
                    8'd94:  exp_lookup = 16'd92;
                    8'd95:  exp_lookup = 16'd86;
                    8'd96:  exp_lookup = 16'd81;
                    8'd97:  exp_lookup = 16'd76;
                    8'd98:  exp_lookup = 16'd72;
                    8'd99:  exp_lookup = 16'd67;
                    8'd100: exp_lookup = 16'd63;
                    8'd101: exp_lookup = 16'd59;
                    8'd102: exp_lookup = 16'd56;
                    8'd103: exp_lookup = 16'd52;
                    8'd104: exp_lookup = 16'd49;
                    8'd105: exp_lookup = 16'd46;
                    8'd106: exp_lookup = 16'd43;
                    8'd107: exp_lookup = 16'd41;
                    8'd108: exp_lookup = 16'd38;
                    8'd109: exp_lookup = 16'd36;
                    8'd110: exp_lookup = 16'd34;
                    8'd111: exp_lookup = 16'd32;
                    8'd112: exp_lookup = 16'd30;
                    8'd113: exp_lookup = 16'd28;
                    8'd114: exp_lookup = 16'd26;
                    8'd115: exp_lookup = 16'd25;
                    8'd116: exp_lookup = 16'd23;
                    8'd117: exp_lookup = 16'd22;
                    8'd118: exp_lookup = 16'd21;
                    8'd119: exp_lookup = 16'd19;
                    8'd120: exp_lookup = 16'd18;
                    8'd121: exp_lookup = 16'd17;
                    8'd122: exp_lookup = 16'd16;
                    8'd123: exp_lookup = 16'd15;
                    8'd124: exp_lookup = 16'd14;
                    8'd125: exp_lookup = 16'd13;
                    8'd126: exp_lookup = 16'd12;
                    8'd127: exp_lookup = 16'd12;
                    8'd128: exp_lookup = 16'd11;

                    default: exp_lookup = 16'd0;
                endcase
            end
        end
    endfunction

    // --------------------------------------------------
    // Sequential control and datapath
    // --------------------------------------------------

    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;

            max_logit <= 32'sd0;
            exp_sum <= 18'd0;
            index <= 2'd0;

            for (int i = 0; i < 4; i++) begin
                logits_reg[i] <= 32'sd0;
                differences[i] <= 33'sd0;
                exp_values[i] <= 16'd0;
                weights_reg[i] <= 16'd0;
            end
        end
        else begin
            case (state)

                IDLE: begin
                    if (start) begin
                        for (int i = 0; i < 4; i++) begin
                            logits_reg[i] <= logits[i];
                        end

                        index <= 2'd0;
                        state <= FIND_MAX;
                    end
                end

                FIND_MAX: begin
                    max_logit <= max_candidate;
                    state <= SUBTRACT_MAX;
                end

                SUBTRACT_MAX: begin
                    for (int i = 0; i < 4; i++) begin
                        differences[i] <=
                            $signed({
                                logits_reg[i][31],
                                logits_reg[i]
                            })
                            -
                            $signed({
                                max_logit[31],
                                max_logit
                            });
                    end

                    index <= 2'd0;
                    state <= LOOKUP_EXP;
                end

                LOOKUP_EXP: begin
                    exp_values[index] <=
                        exp_lookup(differences[index]);

                    if (index == 2'd3) begin
                        index <= 2'd0;
                        state <= SUM_EXP;
                    end
                    else begin
                        index <= index + 2'd1;
                    end
                end

                SUM_EXP: begin
                    exp_sum <=
                        {2'b0, exp_values[0]} +
                        {2'b0, exp_values[1]} +
                        {2'b0, exp_values[2]} +
                        {2'b0, exp_values[3]};

                    index <= 2'd0;
                    state <= START_WEIGHT_DIV;
                end

                START_WEIGHT_DIV: begin
                    state <= WAIT_WEIGHT_DIV;
                end

                WAIT_WEIGHT_DIV: begin
                    if (weight_div_done) begin
                        weights_reg[index] <= {7'd0, weight_div_result};

                        if (index == 2'd3) begin
                            index <= 2'd0;
                            state <= DONE;
                        end else begin
                            index <= index + 2'd1;
                            state <= START_WEIGHT_DIV;
                        end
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
