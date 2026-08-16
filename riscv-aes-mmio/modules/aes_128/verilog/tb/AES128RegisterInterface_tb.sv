`timescale 1ns / 1ps

/**
 * @testbench AES128RegisterInterface_tb
 * @brief Testbench for MMIO register interface and full AES-128 encryption
 *
 * Tests the complete flow:
 *   1. Write 128-bit key via MMIO (0x00-0x0C)
 *   2. Write 128-bit plaintext via MMIO (0x10-0x1C)
 *   3. Trigger encryption via CTRL_REG (0x20)
 *   4. Poll status register until data_ready
 *   5. Read ciphertext via MMIO (0x28-0x34)
 *   6. Verify against FIPS-197 Appendix C.1 known vector
 */

module AES128RegisterInterface_tb;

    logic         clk;
    logic         rst_n;
    logic [5:0]   addr;
    logic [31:0]  wdata;
    logic [31:0]  rdata;
    logic         we;
    logic         re;
    logic         ack;
    logic [127:0] ciphertext;
    logic [127:0] expected_ciphertext;
    logic [31:0]  ct0;
    logic [31:0]  ct1;
    logic [31:0]  ct2;
    logic [31:0]  ct3;

    // ============================================================
    // Register Interface Instantiation
    // ============================================================
    AES128RegisterInterface uut (
        .clk(clk),
        .rst_n(rst_n),
        .addr(addr),
        .wdata(wdata),
        .rdata(rdata),
        .we(we),
        .re(re),
        .ack(ack)
    );

    // ============================================================
    // Test Vectors: FIPS-197 Appendix C.1
    // Key:       00 01 02 03 04 05 06 07 08 09 0A 0B 0C 0D 0E 0F
    // Plaintext: 00 11 22 33 44 55 66 77 88 99 AA BB CC DD EE FF
    // Expected Ciphertext: 69 C4 E0 D8 6A 7B 04 30 D8 CD B7 80 70 B4 C5 5A
    // ============================================================

    // Clock generation
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // Test procedure
    initial begin
        $display("=================================================================");
        $display("AES-128 Register Interface Testbench (FIPS-197 Vector)");
        $display("=================================================================");

        // Initialize
        rst_n = 1'b0;
        we = 1'b0;
        re = 1'b0;
        addr = 6'h00;
        wdata = 32'h0;
        #20;
        rst_n = 1'b1;
        #20;

        $display("\n[TEST 1] Write 128-bit Key (FIPS-197 vector)");
        $display("  Key: 00 01 02 03 04 05 06 07 08 09 0A 0B 0C 0D 0E 0F");

        // Write Key[0] = 0x00010203
        mmio_write(6'h00, 32'h00010203);
        #10;
        // Write Key[1] = 0x04050607
        mmio_write(6'h04, 32'h04050607);
        #10;
        // Write Key[2] = 0x08090A0B
        mmio_write(6'h08, 32'h08090A0B);
        #10;
        // Write Key[3] = 0x0C0D0E0F
        mmio_write(6'h0C, 32'h0C0D0E0F);
        #10;

        $display("\n[TEST 2] Write 128-bit Plaintext");
        $display("  Plaintext: 00 11 22 33 44 55 66 77 88 99 AA BB CC DD EE FF");

        // Write Data_In[0] = 0x00112233
        mmio_write(6'h10, 32'h00112233);
        #10;
        // Write Data_In[1] = 0x44556677
        mmio_write(6'h14, 32'h44556677);
        #10;
        // Write Data_In[2] = 0x8899AABB
        mmio_write(6'h18, 32'h8899AABB);
        #10;
        // Write Data_In[3] = 0xCCDDEEFF
        mmio_write(6'h1C, 32'hCCDDEEFF);
        #10;

        $display("\n[TEST 3] Trigger Encryption (CTRL_START = 1)");
        mmio_write(6'h20, 32'h00000001);  // CTRL_REG: bit 0 = START
        #10;

        $display("\n[TEST 4] Poll Status Register until DATA_READY");
        wait_for_data_ready();

        $display("\n[TEST 5] Read 128-bit Ciphertext");

        mmio_read(6'h28, ct0);
        #10;
        mmio_read(6'h2C, ct1);
        #10;
        mmio_read(6'h30, ct2);
        #10;
        mmio_read(6'h34, ct3);
        #10;

        ciphertext = {ct0, ct1, ct2, ct3};

        $display("  Read Ciphertext: %32h", ciphertext);

        $display("\n[TEST 6] Verify Against Expected (FIPS-197 Appendix C.1)");
    expected_ciphertext = 128'h69C4E0D86A7B0430D8CDB78070B4C55A;

        if (ciphertext == expected_ciphertext) begin
            $display("  PASS: Ciphertext matches FIPS-197 vector!");
            $display("    Expected: 69 C4 E0 D8 6A 7B 04 30 D8 CD B7 80 70 B4 C5 5A");
            $display("    Got:      %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X",
                     ct0[31:24], ct0[23:16], ct0[15:8], ct0[7:0],
                     ct1[31:24], ct1[23:16], ct1[15:8], ct1[7:0],
                     ct2[31:24], ct2[23:16], ct2[15:8], ct2[7:0],
                     ct3[31:24], ct3[23:16], ct3[15:8], ct3[7:0]);
        end
        else begin
            $display("  FAIL: Ciphertext mismatch!");
            $display("    Expected: 69 C4 E0 D8 6A 7B 04 30 D8 CD B7 80 70 B4 C5 5A");
            $display("    Got:      %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X %02X",
                     ct0[31:24], ct0[23:16], ct0[15:8], ct0[7:0],
                     ct1[31:24], ct1[23:16], ct1[15:8], ct1[7:0],
                     ct2[31:24], ct2[23:16], ct2[15:8], ct2[7:0],
                     ct3[31:24], ct3[23:16], ct3[15:8], ct3[7:0]);
            $fatal(1, "Ciphertext mismatch.");
        end

        $display("\n[TEST 7] Test Reset (CTRL_RESET = 1)");
        mmio_write(6'h20, 32'h00000002);  // CTRL_REG: bit 1 = RESET
        #10;

        // Verify all registers cleared
        mmio_read(6'h00, ct0);
        #5;
        mmio_read(6'h10, ct1);
        #5;
        mmio_read(6'h24, ct2);  // Status should be 0x00
        #5;

        if (ct0 == 32'h0 && ct1 == 32'h0 && ct2 == 32'h0) begin
            $display("  PASS: Reset clears all registers");
        end
        else begin
            $display("  FAIL: Reset did not clear registers properly");
            $fatal(1, "Reset behavior mismatch.");
        end

        $display("\n=================================================================");
        $display("All tests passed!");
        $display("=================================================================\n");
        $finish;
    end

    // ============================================================
    // Helper Tasks
    // ============================================================

    task mmio_write(input [5:0] address, input [31:0] data);
        begin
            @(posedge clk);
            we = 1'b1;
            addr = address;
            wdata = data;
            @(posedge clk);
            we = 1'b0;
        end
    endtask

    task mmio_read(input [5:0] address, output [31:0] data);
        begin
            @(posedge clk);
            re = 1'b1;
            addr = address;
            @(posedge clk);
            data = rdata;
            re = 1'b0;
        end
    endtask

    task automatic wait_for_data_ready();
        begin
            logic [31:0] status;
            logic done;
            integer timeout;
            integer max_cycles;

            done = 1'b0;
            timeout = 0;
            max_cycles = 10000;

            while ((timeout < max_cycles) && !done) begin
                mmio_read(6'h24, status);
                #10;
                if (status[1]) begin  // STAT_DATA_READY
                    $display("  Data ready after %0d cycles", timeout);
                    done = 1'b1;
                end
                else begin
                    timeout = timeout + 1;
                end
            end

            if (!done) begin
                $display("  ERROR: Timeout waiting for DATA_READY!");
                $finish(1);
            end
        end
    endtask

endmodule
