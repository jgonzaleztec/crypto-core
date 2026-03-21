`timescale 1ns / 1ps

module AddRoundKey_tb;

    // -------------------------------------------------------
    // Clock & Reset
    // -------------------------------------------------------
    logic        clk;
    logic        rst_n;
    logic        valid_in;
    logic [127:0] state_in;
    logic [127:0] round_key;
    logic [127:0] state_out;
    logic        valid_out;

    initial clk = 0;
    always #5 clk = ~clk;

    // -------------------------------------------------------
    // DUT instantiation
    // -------------------------------------------------------
    AddRoundKey dut (
        .clk      (clk),
        .rst_n    (rst_n),
        .valid_in (valid_in),
        .state_in (state_in),
        .round_key(round_key),
        .state_out(state_out),
        .valid_out(valid_out)
    );

    // -------------------------------------------------------
    // Task: apply one stimulus and check output
    // -------------------------------------------------------
    task automatic apply_and_check(
        input [127:0] stim,
        input [127:0] key,
        input [127:0] expected,
        input string  label
    );
        @(negedge clk);
        state_in  = stim;
        round_key = key;
        valid_in  = 1'b1;

        @(posedge clk); #1;

        if (state_out !== expected) begin
            $display("FAIL [%s]", label);
            $display("  STATE : %032h", stim);
            $display("  KEY   : %032h", key);
            $display("  GOT   : %032h", state_out);
            $display("  EXP   : %032h", expected);
        end else begin
            $display("PASS [%s]  out=%032h", label, state_out);
        end

        @(posedge clk); #1;
        if (valid_out !== 1'b1)
            $display("FAIL [%s] valid_out not asserted", label);

        valid_in = 1'b0;
    endtask

    // -------------------------------------------------------
    // Task: involution check
    // XOR is its own inverse: ARK(ARK(s,k),k) == s
    // Self-contained — uses DUT output only
    // -------------------------------------------------------
    task automatic involution_check();
        logic [127:0] s, k, round1, round2;

        // Source: FIPS-197 Appendix C.1 (page 41)
        // plaintext XOR key = known result, XOR again = plaintext
        s = 128'h00112233445566778899aabbccddeeff;
        k = 128'h000102030405060708090a0b0c0d0e0f;

        @(negedge clk);
        state_in  = s; round_key = k; valid_in = 1'b1;
        @(posedge clk); #1;
        round1 = state_out;

        @(negedge clk);
        state_in  = round1; round_key = k; valid_in = 1'b1;
        @(posedge clk); #1;
        round2 = state_out;

        valid_in = 1'b0;

        if (round2 === s)
            $display("PASS involution_check  ARK(ARK(s,k),k)==s");
        else begin
            $display("FAIL involution_check");
            $display("  original : %032h", s);
            $display("  after x2 : %032h", round2);
        end
    endtask

    // -------------------------------------------------------
    // Task: commutativity check
    // XOR is commutative: ARK(s,k) == ARK(k,s)
    // Self-contained — uses DUT output only
    // -------------------------------------------------------
    task automatic commutativity_check();
        logic [127:0] s, k;
        logic [127:0] out1, out2;

        s = 128'h00112233445566778899aabbccddeeff;
        k = 128'h000102030405060708090a0b0c0d0e0f;

        @(negedge clk);
        state_in  = s; round_key = k; valid_in = 1'b1;
        @(posedge clk); #1;
        out1 = state_out;

        @(negedge clk);
        state_in  = k; round_key = s; valid_in = 1'b1;
        @(posedge clk); #1;
        out2 = state_out;

        valid_in = 1'b0;

        if (out1 === out2)
            $display("PASS commutativity_check  ARK(s,k)==ARK(k,s)");
        else begin
            $display("FAIL commutativity_check");
            $display("  ARK(s,k) : %032h", out1);
            $display("  ARK(k,s) : %032h", out2);
        end
    endtask

    // -------------------------------------------------------
    // Task: bitflip check
    // Flip each of the 128 key bits one at a time and verify
    // exactly that bit flips in the output
    // Self-contained — uses DUT output only
    // -------------------------------------------------------
    task automatic bitflip_check();
        logic [127:0] s, k, k_flipped;
        logic [127:0] out_base, out_flipped;
        integer bit_idx;
        integer errors;
        errors = 0;

        s = 128'hAAAAAAAAAAAAAAAA5555555555555555;
        k = 128'h0F0F0F0F0F0F0F0FF0F0F0F0F0F0F0F0;

        @(negedge clk);
        state_in  = s; round_key = k; valid_in = 1'b1;
        @(posedge clk); #1;
        out_base = state_out;
        valid_in = 1'b0;

        for (bit_idx = 0; bit_idx < 128; bit_idx++) begin
            k_flipped = k ^ (128'h1 << bit_idx);

            @(negedge clk);
            state_in  = s; round_key = k_flipped; valid_in = 1'b1;
            @(posedge clk); #1;
            out_flipped = state_out;
            valid_in = 1'b0;

            if (out_flipped !== (out_base ^ (128'h1 << bit_idx))) begin
                $display("FAIL bitflip_check at bit %0d", bit_idx);
                errors++;
            end
        end

        if (errors == 0)
            $display("PASS bitflip_check (128 single-bit flips)");
        else
            $display("FAIL bitflip_check: %0d error(s)", errors);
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
        $dumpfile("addroundkey_tb.vcd");
        $dumpvars(0, AddRoundKey_tb);

        rst_n     = 1'b0;
        valid_in  = 1'b0;
        state_in  = 128'h0;
        round_key = 128'h0;
        repeat(3) @(posedge clk);

        rst_n = 1'b1;
        repeat(2) @(posedge clk);

        $display("---- AddRoundKey Testbench ----");

        // -------------------------------------------------------
        // Test 1: FIPS-197 Appendix C.1, AES-128 Example (page 41)
        // Initial round key addition (Round 0)
        // IN  (plaintext) : 00112233445566778899aabbccddeeff
        // KEY (round key) : 000102030405060708090a0b0c0d0e0f
        // OUT             : 00102030405060708090a0b0c0d0e0f0
        // -------------------------------------------------------
        apply_and_check(
            128'h00112233445566778899aabbccddeeff,
            128'h000102030405060708090a0b0c0d0e0f,
            128'h00102030405060708090a0b0c0d0e0f0,
            "FIPS-197 App.C.1 p.41 - Round 0 AddRoundKey"
        );

        // -------------------------------------------------------
        // Test 2: FIPS-197 Appendix C.1, AES-128 Example (page 41)
        // Round 1 AddRoundKey
        // IN  (after Round 1 MixColumns): 5f72641557f5bc92f7be3b291db9f91a
        // KEY (round key 1):              d6aa74fdd2af72fadaa678f1d6ab76fe
        // OUT                           : 89d810e8855ace682d1843d8cb128fe4
        // -------------------------------------------------------
        apply_and_check(
            128'h5f72641557f5bc92f7be3b291db9f91a,
            128'hd6aa74fdd2af72fadaa678f1d6ab76fe,
            128'h89d810e8855ace682d1843d8cb128fe4,
            "FIPS-197 App.C.1 p.41 - Round 1 AddRoundKey"
        );

        // -------------------------------------------------------
        // Test 3: All-zero state XOR all-zero key = all-zero
        // -------------------------------------------------------
        apply_and_check(
            128'h00000000000000000000000000000000,
            128'h00000000000000000000000000000000,
            128'h00000000000000000000000000000000,
            "zero XOR zero = zero"
        );

        // -------------------------------------------------------
        // Test 4: All-zero state XOR key = key (identity property)
        // -------------------------------------------------------
        apply_and_check(
            128'h00000000000000000000000000000000,
            128'h00102030405060708090a0b0c0d0e0f0,
            128'h00102030405060708090a0b0c0d0e0f0,
            "zero state XOR key = key"
        );

        // -------------------------------------------------------
        // Test 5: state XOR all-ones key = ~state (inversion)
        // -------------------------------------------------------
        apply_and_check(
            128'hAAAAAAAAAAAAAAAA5555555555555555,
            128'hFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF,
            128'h5555555555555555aaaaaaaaaaaaaaaa,
            "state XOR all-ones = ~state"
        );

        // -------------------------------------------------------
        // Test 6: Involution — ARK(ARK(s,k),k) == s
        // XOR is its own inverse
        // -------------------------------------------------------
        involution_check();

        // -------------------------------------------------------
        // Test 7: Commutativity — ARK(s,k) == ARK(k,s)
        // XOR is commutative
        // -------------------------------------------------------
        commutativity_check();

        // -------------------------------------------------------
        // Test 8: Single bit flip in key flips exactly that bit
        // -------------------------------------------------------
        bitflip_check();

        // -------------------------------------------------------
        // Test 9: Reset behaviour
        // -------------------------------------------------------
        reset_check();

        $display("---- Done ----");
        $finish;
    end

endmodule