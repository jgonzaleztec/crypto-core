`timescale 1ns / 1ps

module SubBytes_tb;

    // -------------------------------------------------------
    // Clock & Reset
    // -------------------------------------------------------
    logic         clk;
    logic         rst_n;
    logic         valid_in;
    logic [127:0] state_in;
    logic [127:0] state_out;
    logic         valid_out;

    initial clk = 0;
    always #5 clk = ~clk;

    // -------------------------------------------------------
    // DUT instantiation
    // -------------------------------------------------------
    SubBytes dut (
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
            $display("FAIL reset_check: valid_out not cleared during reset");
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
        $dumpfile("subbytes_tb.vcd");
        $dumpvars(0, SubBytes_tb);

        rst_n    = 1'b0;
        valid_in = 1'b0;
        state_in = 128'h0;
        repeat(3) @(posedge clk);

        rst_n = 1'b1;
        repeat(2) @(posedge clk);

        $display("---- SubBytes Testbench ----");

        // -------------------------------------------------------
        // Test 1: FIPS-197 Appendix C.1, AES-128 Example (page 41)
        // Round 1 SubBytes input/output
        // IN  : 00102030405060708090a0b0c0d0e0f0
        // OUT : 63cab7040953d051cd60e0e7ba70e18c
        // (same vector, confirms both appendices agree)
        // -------------------------------------------------------
        apply_and_check(
            128'h00102030405060708090a0b0c0d0e0f0,
            128'h63cab7040953d051cd60e0e7ba70e18c,
            "FIPS-197 App.C.1 p.41 - Round 1 SubBytes"
        );

        // -------------------------------------------------------
        // Test 3: FIPS-197 Appendix C.1, Round 2 SubBytes (page 33)
        // IN  (after Round 1 AddRoundKey): 89d810e8855ace682d1843d8cb128fe4
        // OUT (after SubBytes):            a761ca9b97be8b45d8ad1a611fc97369
        // -------------------------------------------------------
        apply_and_check(
            128'h89d810e8855ace682d1843d8cb128fe4,
            128'ha761ca9b97be8b45d8ad1a611fc97369,
            "FIPS-197 App.C.1 p.41 - Round 2 SubBytes"
        );

        // -------------------------------------------------------
        // Test 4: All-zero input
        // sbox[0x00] = 0x63 for all 16 bytes
        // -------------------------------------------------------
        apply_and_check(
            128'h00000000000000000000000000000000,
            128'h63636363636363636363636363636363,
            "all-zero input -> all 0x63"
        );

        // -------------------------------------------------------
        // Test 5: All-0xFF input
        // sbox[0xFF] = 0x16 for all 16 bytes
        // Source: FIPS-197 S-Box table (page 16)
        // -------------------------------------------------------
        apply_and_check(
            128'hffffffffffffffffffffffffffffffff,
            128'h16161616161616161616161616161616,
            "all-0xFF input -> all 0x16"
        );

        // -------------------------------------------------------
        // Test 6: Reset behaviour
        // -------------------------------------------------------
        reset_check();

        $display("---- Done ----");
        $finish;
    end

endmodule