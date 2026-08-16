`timescale 1ns / 1ps

module ShiftRows_tb;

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
    ShiftRows dut (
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
    // Task: idempotency — applying ShiftRows 4 times must
    // return the original state (each row shifts mod 4)
    // -------------------------------------------------------
    task automatic idempotency_check();
        logic [127:0] s;
        integer i;

        s = 128'hDEADBEEFCAFEBABE0123456789ABCDEF;

        for (i = 0; i < 4; i++) begin
            @(negedge clk);
            state_in = s;
            valid_in = 1'b1;
            @(posedge clk); #1;
            s = state_out;
        end

        valid_in = 1'b0;

        if (s === 128'hDEADBEEFCAFEBABE0123456789ABCDEF)
            $display("PASS idempotency_check (4x ShiftRows = identity)");
        else
            $display("FAIL idempotency_check  got=%032h", s);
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
        $dumpfile("shiftrows_tb.vcd");
        $dumpvars(0, ShiftRows_tb);

        rst_n    = 1'b0;
        valid_in = 1'b0;
        state_in = 128'h0;
        repeat(3) @(posedge clk);

        rst_n = 1'b1;
        repeat(2) @(posedge clk);

        $display("---- ShiftRows Testbench ----");

        // -------------------------------------------------------
        // Test 1: FIPS-197 Appendix C.1, AES-128 Example (page 41)
        // Round 1 ShiftRows
        // IN  (after Round 1 SubBytes):   63cab7040953d051cd60e0e7ba70e18c
        // OUT (after ShiftRows):           6353e08c0960e104cd70b751bacad0e7
        // -------------------------------------------------------
        apply_and_check(
            128'h63cab7040953d051cd60e0e7ba70e18c,
            128'h6353e08c0960e104cd70b751bacad0e7,

            "FIPS-197 App.C.1 p.41 - Round 1 ShiftRows"
        );

        // -------------------------------------------------------
        // Test 2: FIPS-197 Appendix C.1, AES-128 Example (page 41)
        // Round 2 ShiftRows
        // IN  (after Round 2 SubBytes):   a761ca9b97be8b45d8ad1a611fc97369
        // OUT (after ShiftRows):           a7be1a6997ad739bd8c9ca451f618b61
        // -------------------------------------------------------
        apply_and_check(
            128'ha761ca9b97be8b45d8ad1a611fc97369,
            128'ha7be1a6997ad739bd8c9ca451f618b61,
            "FIPS-197 App.C.1 p.41 - Round 2 ShiftRows"
        );

        // -------------------------------------------------------
        // Test 3: All-zero input
        // ShiftRows of all zeros must remain all zeros
        // -------------------------------------------------------
        apply_and_check(
            128'h00000000000000000000000000000000,
            128'h00000000000000000000000000000000,
            "all-zero input -> all-zero output"
        );

        // -------------------------------------------------------
        // Test 4: All-0xFF input
        // ShiftRows of all 0xFF must remain all 0xFF
        // -------------------------------------------------------
        apply_and_check(
            128'hffffffffffffffffffffffffffffffff,
            128'hffffffffffffffffffffffffffffffff,
            "all-0xFF input -> all-0xFF output"
        );

        // -------------------------------------------------------
        // Test 5: 4x application must recover original state
        // Each row shifts left by row index mod 4, so 4
        // applications always return to the original state
        // -------------------------------------------------------
        idempotency_check();

        // -------------------------------------------------------
        // Test 6: Reset behaviour
        // -------------------------------------------------------
        reset_check();

        $display("---- Done ----");
        $finish;
    end

endmodule