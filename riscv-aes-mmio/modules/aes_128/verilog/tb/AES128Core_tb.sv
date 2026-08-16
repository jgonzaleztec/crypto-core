`timescale 1ns / 1ps

module AES128Core_tb;

    logic         clk;
    logic         rst_n;
    logic [127:0] plaintext;
    logic [127:0] key;
    logic         valid_in;
    logic [127:0] ciphertext;
    logic         valid_out;

    localparam logic [127:0] FIPS_KEY        = 128'h000102030405060708090A0B0C0D0E0F;
    localparam logic [127:0] FIPS_PLAINTEXT  = 128'h00112233445566778899AABBCCDDEEFF;
    localparam logic [127:0] FIPS_CIPHERTEXT = 128'h69C4E0D86A7B0430D8CDB78070B4C55A;

    AES128Core dut (
        .clk(clk),
        .rst_n(rst_n),
        .plaintext(plaintext),
        .key(key),
        .valid_in(valid_in),
        .ciphertext(ciphertext),
        .valid_out(valid_out)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    initial begin
        integer timeout;

        $dumpfile("aes128core_tb.vcd");
        $dumpvars(0, AES128Core_tb);

        rst_n = 1'b0;
        valid_in = 1'b0;
        plaintext = 128'h0;
        key = 128'h0;

        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        $display("==== AES128Core FIPS-197 Test ====");

        plaintext = FIPS_PLAINTEXT;
        key = FIPS_KEY;

        // Pulse valid_in for one cycle to launch an encryption.
        @(posedge clk);
        valid_in <= 1'b1;
        @(posedge clk);
        valid_in <= 1'b0;

        timeout = 0;
        while ((valid_out !== 1'b1) && (timeout < 400)) begin
            @(posedge clk);
            timeout = timeout + 1;
        end

        if (valid_out !== 1'b1) begin
            $fatal(1, "FAIL: timeout waiting for valid_out.");
        end

        if (ciphertext !== FIPS_CIPHERTEXT) begin
            $display("FAIL: ciphertext mismatch.");
            $display("  expected: %032h", FIPS_CIPHERTEXT);
            $display("  got     : %032h", ciphertext);

            // Debug visibility into internal core state when mismatch occurs.
            $display("  dbg round_key0  : %032h", dut.round_key0);
            $display("  dbg round_key1  : %032h", dut.round_key1);
            $display("  dbg state_in    : %032h", dut.state_in);
            $display("  dbg state_out   : %032h", dut.state_out);
            $fatal(1, "FAIL: AES128Core produced wrong/unknown ciphertext.");
        end

        $display("PASS: ciphertext matches FIPS-197 vector.");
        $display("  ciphertext: %032h", ciphertext);
        $finish;
    end

endmodule
