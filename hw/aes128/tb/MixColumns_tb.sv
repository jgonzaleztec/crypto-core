`timescale 1ns / 1ps

module MixColumns_tb;

    // -------------------------------------------------------
    // Clock & Reset
    // -------------------------------------------------------
    logic        clk;
    logic        rst_n;
    logic        valid_in;
    logic [127:0] state_in;
    logic [127:0] state_out;
    logic        valid_out;

    initial clk = 0;
    always #5 clk = ~clk;

    // -------------------------------------------------------
    // DUT instantiation
    // -------------------------------------------------------
    MixColumns dut (
        .clk      (clk),
        .rst_n    (rst_n),
        .valid_in (valid_in),
        .state_in (state_in),
        .state_out(state_out),
        .valid_out(valid_out)
    );

    // -------------------------------------------------------
    // Task: apply one stimulus and check output
    // -------------------------------------------------------
    task automatic apply_and_check(
        input [127:0] stim,
        input [127:0] expected,
        input string  label
    );
        @(negedge clk);
        state_in = stim;
        valid_in = 1'b1;

        @(posedge clk); #1;

        if (state_out !== expected) begin
            $display("FAIL [%s]", label);
            $display("  IN  : %032h", stim);
            $display("  GOT : %032h", state_out);
            $display("  EXP : %032h", expected);
        end else begin
            $display("PASS [%s]  out=%032h", label, state_out);
        end

        @(posedge clk); #1;
        if (valid_out !== 1'b1)
            $display("FAIL [%s] valid_out not asserted", label);

        valid_in = 1'b0;
    endtask

    // -------------------------------------------------------
    // Task: linearity check
    // MixColumns is linear over GF(2):
    //   MC(a XOR b) == MC(a) XOR MC(b)
    // Does not require a reference model — the property
    // is self-contained using the DUT output itself
    // -------------------------------------------------------
    task automatic linearity_check();
        logic [127:0] a, b, ab;
        logic [127:0] mc_a, mc_b, mc_ab;

        a  = 128'h3243f6a8885a308d313198a2e0370734;
        b  = 128'hae2d8a571e03ac9c9eb76fad92278e34;
        ab = a ^ b;

        @(negedge clk);
        state_in = a; valid_in = 1'b1;
        @(posedge clk); #1;
        mc_a = state_out;

        @(negedge clk);
        state_in = b; valid_in = 1'b1;
        @(posedge clk); #1;
        mc_b = state_out;

        @(negedge clk);
        state_in = ab; valid_in = 1'b1;
        @(posedge clk); #1;
        mc_ab = state_out;

        valid_in = 1'b0;

        if (mc_ab === (mc_a ^ mc_b))
            $display("PASS linearity_check  MC(a^b)==MC(a)^MC(b)");
        else begin
            $display("FAIL linearity_check");
            $display("  MC(a)   : %032h", mc_a);
            $display("  MC(b)   : %032h", mc_b);
            $display("  MC(a^b) : %032h", mc_ab);
            $display("  XOR     : %032h", mc_a ^ mc_b);
        end
    endtask

    // -------------------------------------------------------
    // Task: reset check
    // -------------------------------------------------------
    task automatic reset_check();
        @(negedge clk);
        valid_in = 1'b1;
        @(posedge clk);

        @(negedge clk);
        rst_n    = 1'b0;
        @(posedge clk); #1;

        if (valid_out !== 1'b0)
            $display("FAIL reset_check: valid_out not cleared");
        else
            $display("PASS reset_check: valid_out cleared on rst_n");

        @(negedge clk);
        rst_n    = 1'b1;
        valid_in = 1'b0;
        @(posedge clk);
    endtask

    // -------------------------------------------------------
    // Main stimulus
    // -------------------------------------------------------
    initial begin
        $dumpfile("mixcolumns_tb.vcd");
        $dumpvars(0, MixColumns_tb);

        rst_n    = 1'b0;
        valid_in = 1'b0;
        state_in = 128'h0;
        repeat(3) @(posedge clk);

        rst_n = 1'b1;
        repeat(2) @(posedge clk);

        $display("---- MixColumns Testbench ----");

        // -------------------------------------------------------
        // Test 1: FIPS-197 Appendix C.1, AES-128 Example (page 41)
        // Round 1 MixColumns
        // IN  (after Round 1 ShiftRows):  6353e08c0960e104cd70b751bacad0e7
        // OUT (after MixColumns):          5f72641557f5bc92f7be3b291db9f91a
        // -------------------------------------------------------
        apply_and_check(
            128'h6353e08c0960e104cd70b751bacad0e7,
            128'h5f72641557f5bc92f7be3b291db9f91a,
            "FIPS-197 App.C.1 p.41 - Round 1 MixColumns"
        );

        // -------------------------------------------------------
        // Test 2: FIPS-197 Appendix C.1, AES-128 Example (page 41)
        // Round 2 MixColumns
        // IN  (after Round 2 ShiftRows):  a7be1a6997ad739bd8c9ca451f618b61
        // OUT (after MixColumns):          ff87968431d86a51645151fa773ad009
        // -------------------------------------------------------
        apply_and_check(
            128'ha7be1a6997ad739bd8c9ca451f618b61,
            128'hff87968431d86a51645151fa773ad009,
            "FIPS-197 App.C.1 p.41 - Round 2 MixColumns"
        );

        // -------------------------------------------------------
        // Test 3: FIPS-197 Section 4.2.1 (page 11)
        // Known single-column vectors packed into one state
        // col 0: db135345 -> 8e4da1bc
        // col 1: f20a225c -> 9fdc589d
        // col 2: 01010101 -> 01010101  (fixed point)
        // col 3: c6c6c6c6 -> c6c6c6c6  (fixed point)
        // -------------------------------------------------------
        apply_and_check(
            128'hdb135345f20a225c01010101c6c6c6c6,
            128'h8e4da1bc9fdc589d01010101c6c6c6c6,
            "FIPS-197 Sec.4.2.1 p.11 - known column vectors"
        );

        // -------------------------------------------------------
        // Test 4: All-zero input is a fixed point
        // MC(0x00 * 16) = 0x00 * 16
        // -------------------------------------------------------
        apply_and_check(
            128'h00000000000000000000000000000000,
            128'h00000000000000000000000000000000,
            "all-zero fixed point"
        );

        // -------------------------------------------------------
        // Test 5: Linearity over GF(2)
        // MC(a ^ b) == MC(a) ^ MC(b)
        // Self-contained property — no external reference needed
        // -------------------------------------------------------
        linearity_check();

        // -------------------------------------------------------
        // Test 6: Reset behaviour
        // -------------------------------------------------------
        reset_check();

        $display("---- Done ----");
        $finish;
    end

endmodule