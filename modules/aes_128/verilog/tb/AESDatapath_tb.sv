`timescale 1ns / 1ps

module AESDatapath_tb;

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
    logic        use_subbytes;
    logic        use_shiftrows;
    logic        use_mixcolumns;
	 

    initial clk = 0;
    always #5 clk = ~clk;

    // -------------------------------------------------------
    // DUT instantiation
    // -------------------------------------------------------
    AESDatapath dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .valid_in      (valid_in),
        .state_in      (state_in),
        .round_key     (round_key),
        .state_out     (state_out),
        .valid_out     (valid_out),
        .use_subbytes  (use_subbytes),
        .use_shiftrows (use_shiftrows),
        .use_mixcolumns(use_mixcolumns)
    );
	 


    // -------------------------------------------------------
    // Task: apply one stimulus and check output
    // -------------------------------------------------------
    task automatic apply_and_check(
        input [127:0] stim,
        input [127:0] key,
        input logic   en_sb,
        input logic   en_sr,
        input logic   en_mc,
        input [127:0] expected,
        input string  label
    );
        @(negedge clk);
        state_in       = stim;
        round_key      = key;
        use_subbytes   = en_sb;
        use_shiftrows  = en_sr;
        use_mixcolumns = en_mc;
        valid_in       = 1'b1;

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
    // Main stimulus
    // -------------------------------------------------------
    initial begin
        $dumpfile("aesdatapath_tb.vcd");
        $dumpvars(0, AESDatapath_tb);

        // Initialise
        rst_n          = 1'b0;
        valid_in       = 1'b0;
        state_in       = 128'h0;
        round_key      = 128'h0;
        use_subbytes   = 1'b0;
        use_shiftrows  = 1'b0;
        use_mixcolumns = 1'b0;
        repeat(3) @(posedge clk);

        rst_n = 1'b1;
        repeat(2) @(posedge clk);

        $display("---- AESDatapath Testbench ----");

        // -------------------------------------------------------
        // Test 1: INIT_ROUND
        // use_subbytes=0, use_shiftrows=0, use_mixcolumns=0
        // Only AddRoundKey runs: out = state XOR round_key
        // state    : 00112233445566778899aabbccddeeff
        // key      : 000102030405060708090a0b0c0d0e0f
        // expected : 00102030405060708090a0b0c0d0e0f0  (byte-wise XOR)
        // -------------------------------------------------------
        apply_and_check(
            128'h00112233445566778899aabbccddeeff,
            128'h000102030405060708090a0b0c0d0e0f,
            1'b0, 1'b0, 1'b0,
            128'h00102030405060708090a0b0c0d0e0f0,  // state ^ key
            "INIT_ROUND (ARK only)"
        );

        // -------------------------------------------------------
        // Test 2: NORMAL_ROUND
        // use_subbytes=1, use_shiftrows=1, use_mixcolumns=1
        // All stages active — full AES round
        // state    : 00102030405060708090a0b0c0d0e0f0
        //            (result of INIT_ROUND above)
        // key      : d6aa74fdd2af72fadaa678f1d6ab76fe
        // expected : 89d810e8855ace682d1843d8cb128fe4
        //            (FIPS-197 Appendix B, round 1 output)
        // -------------------------------------------------------
        apply_and_check(
            128'h00102030405060708090a0b0c0d0e0f0,
            128'hd6aa74fdd2af72fadaa678f1d6ab76fe,
            1'b1, 1'b1, 1'b1,
            128'h89d810e8855ace682d1843d8cb128fe4,
            "NORMAL_ROUND (SB+SR+MC+ARK, FIPS-197)"
        );

        // -------------------------------------------------------
        // Test 3: FINAL_ROUND
        // use_subbytes=1, use_shiftrows=1, use_mixcolumns=0
        // MixColumns skipped — matches AES final round
        // state    : 00112233445566778899aabbccddeeff
        // key      : d6aa74fdd2af72fadaa678f1d6ab76fe
        // expected : computed as SB -> SR -> ARK (no MC)
        // -------------------------------------------------------
        // Replace the hardcoded expected with the value Python gives you
        apply_and_check(
            128'h00112233445566778899aabbccddeeff,
            128'hd6aa74fdd2af72fadaa678f1d6ab76fe,
            1'b1, 1'b1, 1'b0,
            128'hb556d8ebc9415a391e67eb049d294514, // <-- replace with Python output
            "FINAL_ROUND (SB+SR+ARK, no MC)"
        );

        // -------------------------------------------------------
        // Test 4: ARK only with all-zero inputs
        // -------------------------------------------------------
        apply_and_check(
            128'h00000000000000000000000000000000,
            128'h00000000000000000000000000000000,
            1'b0, 1'b0, 1'b0,
            128'h00000000000000000000000000000000,
            "ARK only, all-zero"
        );

        // -------------------------------------------------------
        // Test 5: SubBytes + ARK only (no SR, no MC)
        // state    : 00102030405060708090a0b0c0d0e0f0
        // SB maps each byte through the S-Box, then XOR with key
        // -------------------------------------------------------
        apply_and_check(
            128'h00102030405060708090a0b0c0d0e0f0,
            128'h00000000000000000000000000000000,
            1'b1, 1'b0, 1'b0,
            128'h63cab7040953d051cd60e0e7ba70e18c,
            "SB+ARK only (zero key)"
        );

        $display("---- Done ----");
        $finish;
    end

endmodule