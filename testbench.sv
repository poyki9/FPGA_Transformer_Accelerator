`timescale 1ns/1ps

module Transformer_Block_Top_tb;

    localparam int MAX_CYCLES = 20000;

    logic clk   = 1'b0;
    logic reset = 1'b1;
    logic start = 1'b0;

    logic signed [7:0] X   [0:3][0:3];
    logic signed [7:0] WQ  [0:3][0:3];
    logic signed [7:0] WK  [0:3][0:3];
    logic signed [7:0] WV  [0:3][0:3];
    logic signed [7:0] WO8 [0:3][0:3];

    logic signed [7:0] W1 [0:3][0:3];
    logic signed [7:0] W2 [0:3][0:3];
    logic signed [7:0] b1 [0:3];
    logic signed [7:0] b2 [0:3];

    logic signed [7:0] gamma1 [0:3];
    logic signed [7:0] beta1  [0:3];
    logic signed [7:0] gamma2 [0:3];
    logic signed [7:0] beta2  [0:3];

    wire signed [7:0] Z8 [0:3][0:3];
    wire busy, done;

    int expected_r1 [0:3][0:3];
    int expected_n  [0:3][0:3];
    int expected_f  [0:3][0:3];
    int expected_r2 [0:3][0:3];
    int expected_z  [0:3][0:3];

    int passed = 0;

    Transformer_Block_Top #(.SHIFT(4)) dut (
        .clk(clk), .reset(reset), .start(start),
        .X(X), .WQ(WQ), .WK(WK), .WV(WV), .WO8(WO8),
        .gamma1(gamma1), .beta1(beta1),
        .W1(W1), .W2(W2), .b1(b1), .b2(b2),
        .gamma2(gamma2), .beta2(beta2),
        .Z8(Z8), .busy(busy), .done(done)
    );

    always #5 clk = ~clk;

    function automatic int sat8(input int value);
        if (value > 127)
            return 127;
        if (value < -128)
            return -128;
        return value;
    endfunction

    // Match Softmax_Row_4's exponential lookup table.
    function automatic int reference_exp(input int delta);
        int index;
        real exponent;

        if (delta < -2048)
            return 0;

        index = (-delta) / 16;
        exponent = -$itor(index) / 16.0;
        return $rtoi(32768.0 * $exp(exponent) + 0.5);
    endfunction

    // Integer floor square root. A 32-bit candidate squared fits in 64 bits.
    function automatic int unsigned isqrt(input longint unsigned value);
        longint unsigned root, candidate;

        root = 0;
        for (int i = 31; i >= 0; i--) begin
            candidate = root | (64'd1 << i);
            if (candidate * candidate <= value)
                root = candidate;
        end
        return root[31:0];
    endfunction

    function automatic int norm_element(
        input int x0, x1, x2, x3,
        input int selected, gain, offset
    );
        int sum, d0, d1, d2, d3, root, normalized;
        longint unsigned square_sum;

        sum = x0 + x1 + x2 + x3;
        d0 = 4*x0 - sum;
        d1 = 4*x1 - sum;
        d2 = 4*x2 - sum;
        d3 = 4*x3 - sum;

        square_sum = d0*d0 + d1*d1 + d2*d2 + d3*d3;
        root = isqrt((square_sum + 64'd1) << 16);

        // Signed division truncates toward zero.
        normalized = (8192 * (4*selected - sum)) / root;
        return sat8(((normalized * gain) >>> 4) + offset);
    endfunction

    task automatic calculate_attention_residual;
        int q8 [0:3][0:3];
        int k8 [0:3][0:3];
        int v8 [0:3][0:3];
        int logits  [0:3][0:3];
        int weights [0:3][0:3];
        int context_ref [0:3][0:3];
        int exp_values  [0:3];
        int aq, ak, av, acc, max_logit, exp_sum;

        // Q, K, and V projections.
        for (int r = 0; r < 4; r++) begin
            for (int c = 0; c < 4; c++) begin
                aq = 0;
                ak = 0;
                av = 0;

                for (int k = 0; k < 4; k++) begin
                    aq += int'($signed(X[r][k]))
                        * int'($signed(WQ[k][c]));
                    ak += int'($signed(X[r][k]))
                        * int'($signed(WK[k][c]));
                    av += int'($signed(X[r][k]))
                        * int'($signed(WV[k][c]));
                end

                q8[r][c] = sat8(aq >>> 4);
                k8[r][c] = sat8(ak >>> 4);
                v8[r][c] = sat8(av >>> 4);
            end
        end

        // Q × K transpose, followed by score scaling.
        for (int r = 0; r < 4; r++) begin
            for (int c = 0; c < 4; c++) begin
                acc = 0;
                for (int k = 0; k < 4; k++)
                    acc += q8[r][k] * k8[c][k];

                logits[r][c] = acc >>> 1;
            end
        end

        // Softmax is computed independently for each query row.
        for (int r = 0; r < 4; r++) begin
            max_logit = logits[r][0];
            for (int c = 1; c < 4; c++)
                if (logits[r][c] > max_logit)
                    max_logit = logits[r][c];

            exp_sum = 0;
            for (int c = 0; c < 4; c++) begin
                exp_values[c] = reference_exp(logits[r][c] - max_logit);
                exp_sum += exp_values[c];
            end

            for (int c = 0; c < 4; c++)
                weights[r][c] = (256 * exp_values[c]) / exp_sum;
        end

        // Context = attention weights × V.
        for (int r = 0; r < 4; r++) begin
            for (int c = 0; c < 4; c++) begin
                acc = 0;
                for (int k = 0; k < 4; k++)
                    acc += weights[r][k] * v8[k][c];

                context_ref[r][c] = sat8(acc >>> 8);
            end
        end

        // Output projection and first residual.
        for (int r = 0; r < 4; r++) begin
            for (int c = 0; c < 4; c++) begin
                acc = 0;
                for (int k = 0; k < 4; k++)
                    acc += context_ref[r][k] * int'($signed(WO8[k][c]));

                expected_r1[r][c] =
                    sat8(int'($signed(X[r][c])) + sat8(acc >>> 4));
            end
        end
    endtask

    task automatic calculate_expected;
        int hidden [0:3][0:3];
        int acc, h;

        calculate_attention_residual();

        // First LayerNorm.
        for (int r = 0; r < 4; r++) begin
            for (int c = 0; c < 4; c++) begin
                expected_n[r][c] = norm_element(
                    expected_r1[r][0], expected_r1[r][1],
                    expected_r1[r][2], expected_r1[r][3],
                    expected_r1[r][c],
                    int'($signed(gamma1[c])), int'($signed(beta1[c]))
                );
            end
        end

        // First FFN layer and ReLU.
        for (int r = 0; r < 4; r++) begin
            for (int c = 0; c < 4; c++) begin
                acc = 16 * int'($signed(b1[c]));
                for (int k = 0; k < 4; k++)
                    acc += expected_n[r][k] * int'($signed(W1[k][c]));

                h = sat8(acc >>> 4);
                hidden[r][c] = (h < 0) ? 0 : h;
            end
        end

        // Second FFN layer and second residual.
        for (int r = 0; r < 4; r++) begin
            for (int c = 0; c < 4; c++) begin
                acc = 16 * int'($signed(b2[c]));
                for (int k = 0; k < 4; k++)
                    acc += hidden[r][k] * int'($signed(W2[k][c]));

                expected_f[r][c] = sat8(acc >>> 4);
                expected_r2[r][c] =
                    sat8(expected_n[r][c] + expected_f[r][c]);
            end
        end

        // Second LayerNorm.
        for (int r = 0; r < 4; r++) begin
            for (int c = 0; c < 4; c++) begin
                expected_z[r][c] = norm_element(
                    expected_r2[r][0], expected_r2[r][1],
                    expected_r2[r][2], expected_r2[r][3],
                    expected_r2[r][c],
                    int'($signed(gamma2[c])), int'($signed(beta2[c]))
                );
            end
        end
    endtask

    task automatic default_inputs;
        for (int r = 0; r < 4; r++) begin
            for (int c = 0; c < 4; c++) begin
                X[r][c]   = 0;
                WQ[r][c]  = 0;
                WK[r][c]  = 0;
                WV[r][c]  = 0;
                WO8[r][c] = 0;
                W1[r][c]  = 0;
                W2[r][c]  = 0;
            end
        end

        for (int c = 0; c < 4; c++) begin
            gamma1[c] = 16;
            gamma2[c] = 16;
            beta1[c]  = 0;
            beta2[c]  = 0;
            b1[c]     = 0;
            b2[c]     = 0;
        end
    endtask

    task automatic disturb_inputs;
        for (int r = 0; r < 4; r++) begin
            for (int c = 0; c < 4; c++) begin
                X[r][c]   = -71;
                WQ[r][c]  = 19;
                WK[r][c]  = -17;
                WV[r][c]  = 23;
                WO8[r][c] = -29;
                W1[r][c]  = 37;
                W2[r][c]  = -41;
            end
        end

        for (int c = 0; c < 4; c++) begin
            gamma1[c] = -32;
            beta1[c]  = 47;
            gamma2[c] = 0;
            beta2[c]  = 91;
            b1[c]     = -63;
            b2[c]     = 55;
        end
    endtask

    task automatic check_element(
        input string test_name, stage_name,
        input int r, c,
        input logic signed [7:0] actual,
        input int expected
    );
        // Case inequality detects both mismatches and X/Z bits.
        if (actual !== expected[7:0])
            $fatal(1, "%s: %s[%0d][%0d] = %0d (0x%h), expected %0d",
                   test_name, stage_name, r, c, actual, actual, expected);
    endtask

    task automatic apply_reset;
        @(negedge clk);
        reset = 1'b1;
        start = 1'b0;

        repeat (2) @(negedge clk);

        if (busy !== 1'b0 || done !== 1'b0)
            $fatal(1, "Reset did not clear busy/done");

        for (int r = 0; r < 4; r++)
            for (int c = 0; c < 4; c++)
                check_element("Reset", "Z8", r, c, Z8[r][c], 0);

        reset = 1'b0;
    endtask

    task automatic run_test(
        input string test_name,
        input bit stress_handshake
    );
        logic signed [7:0] previous_z [0:3][0:3];
        int cycles;

        @(negedge clk);

        if (busy !== 1'b0 || done !== 1'b0)
            $fatal(1, "%s: DUT not idle before start", test_name);

        // Compute from the original inputs before changing anything.
        calculate_expected();

        for (int r = 0; r < 4; r++)
            for (int c = 0; c < 4; c++)
                previous_z[r][c] = Z8[r][c];

        start = 1'b1;
        @(negedge clk);  // The intervening rising edge accepted start.
        start = 1'b0;

        if (busy !== 1'b1 || done !== 1'b0)
            $fatal(1, "%s: request was not accepted", test_name);

        if (stress_handshake)
            disturb_inputs();

        cycles = 0;
        while (done !== 1'b1) begin
            if (busy !== 1'b1)
                $fatal(1, "%s: busy dropped before done", test_name);

            for (int r = 0; r < 4; r++)
                for (int c = 0; c < 4; c++)
                    if (Z8[r][c] !== previous_z[r][c])
                        $fatal(1, "%s: Z8[%0d][%0d] changed before done",
                               test_name, r, c);

            // A second one-cycle start pulse must be ignored.
            start = stress_handshake && (cycles == 4);
            @(negedge clk);
            cycles++;

            if (cycles >= MAX_CYCLES && done !== 1'b1)
                $fatal(1, "%s: timed out waiting for done", test_name);
        end

        start = 1'b0;

        if (busy !== 1'b1)
            $fatal(1, "%s: busy must be high in DONE", test_name);

        // Check the matrices in pipeline order.
        for (int r = 0; r < 4; r++)
            for (int c = 0; c < 4; c++)
                check_element(test_name, "first residual", r, c,
                    dut.u_attention_norm.residual_result[r][c],
                    expected_r1[r][c]);

        for (int r = 0; r < 4; r++)
            for (int c = 0; c < 4; c++)
                check_element(test_name, "N8", r, c,
                    dut.N8[r][c], expected_n[r][c]);

        for (int r = 0; r < 4; r++)
            for (int c = 0; c < 4; c++)
                check_element(test_name, "F8", r, c,
                    dut.F8[r][c], expected_f[r][c]);

        for (int r = 0; r < 4; r++)
            for (int c = 0; c < 4; c++)
                check_element(test_name, "R2_8", r, c,
                    dut.R2_8[r][c], expected_r2[r][c]);

        for (int r = 0; r < 4; r++)
            for (int c = 0; c < 4; c++)
                check_element(test_name, "Z8", r, c,
                    Z8[r][c], expected_z[r][c]);

        // DONE lasts one cycle; Z8 stays valid afterward.
        repeat (3) begin
            @(negedge clk);

            if (busy !== 1'b0 || done !== 1'b0)
                $fatal(1, "%s: unexpected activity after DONE", test_name);

            for (int r = 0; r < 4; r++)
                for (int c = 0; c < 4; c++)
                    check_element(test_name, "held Z8", r, c,
                        Z8[r][c], expected_z[r][c]);
        end

        passed++;
        $display("PASS: %s (latency: %0d cycles)", test_name, cycles);
    endtask

    initial begin
        default_inputs();
        apply_reset();
        run_test("All zeros", 1'b0);

        // N8 = [16, 32, 48, 64]; F8 = [0, 0, 0, 16].
        default_inputs();
        for (int c = 0; c < 4; c++) begin
            gamma1[c] = 0;
            beta1[c]  = 16 * (c + 1);
        end
        b2[3] = 16;

        run_test("Known second residual and LayerNorm", 1'b0);

        for (int r = 0; r < 4; r++) begin
            check_element("Known row", "Z8", r, 0, Z8[r][0], -18);
            check_element("Known row", "Z8", r, 1, Z8[r][1],  -8);
            check_element("Known row", "Z8", r, 2, Z8[r][2],   2);
            check_element("Known row", "Z8", r, 3, Z8[r][3],  24);
        end

        // Diagonal scores dominate: row 0 logits are [512, 0, 0, 0].
        // The resulting row 0 attention weights are [182, 24, 24, 24].
        default_inputs();
        for (int i = 0; i < 4; i++) begin
            X[i][i]   = 32;
            WQ[i][i]  = 16;
            WK[i][i]  = 16;
            WV[i][i]  = 16;
            WO8[i][i] = 16;
        end

        run_test("Nonuniform attention favors matching token", 1'b0);

        for (int r = 0; r < 4; r++) begin
            for (int c = 0; c < 4; c++) begin
                check_element("Known nonuniform", "first residual", r, c,
                    dut.u_attention_norm.residual_result[r][c],
                    (r == c) ? 54 : 3);

                check_element("Known nonuniform", "Z8", r, c,
                    Z8[r][c], (r == c) ? 27 : -9);
            end
        end

        // Distinct WQ and WK exercise cases where Q × K^T is asymmetric.
        // Run consecutive requests without resetting.
        for (int t = 0; t < 8; t++) begin
            default_inputs();

            for (int r = 0; r < 4; r++) begin
                for (int c = 0; c < 4; c++) begin
                    X[r][c]   = int'($urandom_range(128, 0)) - 64;
                    WQ[r][c]  = int'($urandom_range( 32, 0)) - 16;
                    WK[r][c]  = int'($urandom_range( 32, 0)) - 16;
                    WV[r][c]  = int'($urandom_range( 32, 0)) - 16;
                    WO8[r][c] = int'($urandom_range( 32, 0)) - 16;
                    W1[r][c]  = int'($urandom_range( 64, 0)) - 32;
                    W2[r][c]  = int'($urandom_range( 64, 0)) - 32;
                end
            end

            for (int c = 0; c < 4; c++) begin
                gamma1[c] = 8 + 4*c;
                gamma2[c] = 24 - 4*c;
                beta1[c]  = c - 2;
                beta2[c]  = 2 - c;
                b1[c]     = int'($urandom_range(32, 0)) - 16;
                b2[c]     = int'($urandom_range(32, 0)) - 16;
            end

            run_test($sformatf("Signed weights request %0d", t),
                     (t % 2) == 0);
        end

        // Cancel an active request with synchronous reset.
        default_inputs();
        X[0][0] = 52;

        @(negedge clk);
        start = 1'b1;
        @(negedge clk);
        start = 1'b0;

        repeat (10) @(negedge clk);
        if (busy !== 1'b1 || done !== 1'b0)
            $fatal(1, "Expected an active request before reset");

        apply_reset();

        repeat (4) begin
            @(negedge clk);
            if (busy !== 1'b0 || done !== 1'b0)
                $fatal(1, "Unexpected activity after reset");
        end

        default_inputs();
        for (int r = 0; r < 4; r++)
            for (int c = 0; c < 4; c++)
                X[r][c] = 16 * (c + 1) - 4*r;

        run_test("Recovery after mid-request reset", 1'b0);

        $display("ALL TESTS PASSED: %0d completed requests", passed);
        $finish;
    end

endmodule