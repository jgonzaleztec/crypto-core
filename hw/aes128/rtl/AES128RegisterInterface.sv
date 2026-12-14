`timescale 1ns / 1ps

/**
 * @module AES128RegisterInterface
 * @brief Top-level MMIO interface for AES-128 accelerator control
 *
 * Register Map (32-bit aligned):
 *   0x00-0x0C: KEY_REG[0..3]      — 128-bit encryption key
 *   0x10-0x1C: DATA_IN[0..3]      — 128-bit plaintext
 *   0x20: CTRL_REG                — Control (bit 0=start, bit 1=reset)
 *   0x24: STAT_REG                — Status (bit 0=busy, bit 1=data_ready)
 *   0x28-0x34: DATA_OUT[0..3]     — 128-bit ciphertext (read-only)
 */

module AES128RegisterInterface #(
    parameter ADDR_WIDTH = 6,
    parameter DATA_WIDTH = 32
) (
    input  logic                  clk,
    input  logic                  rst_n,

    // MMIO Bus
    input  logic [ADDR_WIDTH-1:0] addr,
    input  logic [DATA_WIDTH-1:0] wdata,
    output logic [DATA_WIDTH-1:0] rdata,
    input  logic                  we,
    input  logic                  re,

    output logic                  ack
);

    // ============================================================
    // Register Address Map Constants
    // ============================================================
    localparam [ADDR_WIDTH-1:0] KEY_BASE      = 6'h00;
    localparam [ADDR_WIDTH-1:0] DATA_IN_BASE  = 6'h10;
    localparam [ADDR_WIDTH-1:0] CTRL_REG_ADDR = 6'h20;
    localparam [ADDR_WIDTH-1:0] STAT_REG_ADDR = 6'h24;
    localparam [ADDR_WIDTH-1:0] DATA_OUT_BASE = 6'h28;

    // ============================================================
    // Control Bits
    // ============================================================
    localparam CTRL_START = 1'b1;   // bit 0
    localparam CTRL_RESET = 1'b1;   // bit 1

    // Status Bits
    localparam STAT_BUSY = 1'b1;        // bit 0
    localparam STAT_DATA_READY = 1'b1;  // bit 1

    // ============================================================
    // Register Bank
    // ============================================================
    logic [31:0] key_reg[0:3];         // 128-bit key (4 x 32-bit)
    logic [31:0] data_in_reg[0:3];     // 128-bit plaintext (4 x 32-bit)
    logic [31:0] data_out_reg[0:3];    // 128-bit ciphertext (4 x 32-bit)
    logic [31:0] ctrl_reg;             // Control register
    logic [31:0] stat_reg;             // Status register

    // ============================================================
    // AES Core Integration
    // ============================================================
    logic        aes_valid_in;
    logic [127:0] aes_plaintext;
    logic [127:0] aes_key;
    logic        aes_valid_out;
    logic [127:0] aes_ciphertext;

    // Compose 128-bit values from 4 x 32-bit registers
    assign aes_plaintext = {data_in_reg[0], data_in_reg[1], data_in_reg[2], data_in_reg[3]};
    assign aes_key       = {key_reg[0], key_reg[1], key_reg[2], key_reg[3]};

    // Decompose 128-bit ciphertext back to registers
    always_comb begin
        {data_out_reg[0], data_out_reg[1], data_out_reg[2], data_out_reg[3]} = aes_ciphertext;
    end

    // ============================================================
    // AES128Core Instantiation
    // ============================================================
    AES128Core u_aes_core (
        .clk         (clk),
        .rst_n       (rst_n),
        .plaintext   (aes_plaintext),
        .key         (aes_key),
        .valid_in    (aes_valid_in),
        .ciphertext  (aes_ciphertext),
        .valid_out   (aes_valid_out)
    );

    // ============================================================
    // MMIO Read Logic
    // ============================================================
    always_comb begin
        rdata = 32'h0;

        if (re) begin
            casez (addr)
                // KEY registers (read-write)
                6'h00: rdata = key_reg[0];
                6'h04: rdata = key_reg[1];
                6'h08: rdata = key_reg[2];
                6'h0C: rdata = key_reg[3];

                // DATA_IN registers (read-write)
                6'h10: rdata = data_in_reg[0];
                6'h14: rdata = data_in_reg[1];
                6'h18: rdata = data_in_reg[2];
                6'h1C: rdata = data_in_reg[3];

                // CTRL register (read-write)
                6'h20: rdata = ctrl_reg;

                // STAT register (read-only)
                6'h24: rdata = stat_reg;

                // DATA_OUT registers (read-only)
                6'h28: rdata = data_out_reg[0];
                6'h2C: rdata = data_out_reg[1];
                6'h30: rdata = data_out_reg[2];
                6'h34: rdata = data_out_reg[3];

                default: rdata = 32'h0;
            endcase
        end
    end

    // ============================================================
    // MMIO Write Logic & Control State Machine
    // ============================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // Reset all registers
            key_reg[0] <= 32'h0;
            key_reg[1] <= 32'h0;
            key_reg[2] <= 32'h0;
            key_reg[3] <= 32'h0;

            data_in_reg[0] <= 32'h0;
            data_in_reg[1] <= 32'h0;
            data_in_reg[2] <= 32'h0;
            data_in_reg[3] <= 32'h0;

            ctrl_reg <= 32'h0;
            stat_reg <= 32'h0;  // Start with not-busy, no data ready

            aes_valid_in <= 1'b0;
        end
        else begin
            // Default: AES core not triggered
            aes_valid_in <= 1'b0;

            if (we) begin
                casez (addr)
                    // KEY registers
                    6'h00: key_reg[0] <= wdata;
                    6'h04: key_reg[1] <= wdata;
                    6'h08: key_reg[2] <= wdata;
                    6'h0C: key_reg[3] <= wdata;

                    // DATA_IN registers
                    6'h10: data_in_reg[0] <= wdata;
                    6'h14: data_in_reg[1] <= wdata;
                    6'h18: data_in_reg[2] <= wdata;
                    6'h1C: data_in_reg[3] <= wdata;

                    // CTRL register
                    6'h20: begin
                        ctrl_reg <= wdata;

                        // Reset bit
                        if (wdata[1]) begin
                            key_reg[0] <= 32'h0;
                            key_reg[1] <= 32'h0;
                            key_reg[2] <= 32'h0;
                            key_reg[3] <= 32'h0;

                            data_in_reg[0] <= 32'h0;
                            data_in_reg[1] <= 32'h0;
                            data_in_reg[2] <= 32'h0;
                            data_in_reg[3] <= 32'h0;

                            stat_reg <= 32'h0;
                            ctrl_reg <= 32'h0;
                        end
                        // Start bit (triggers encryption)
                        else if (wdata[0]) begin
                            stat_reg[0] <= 1'b1;  // Set BUSY
                            stat_reg[1] <= 1'b0;  // Clear DATA_READY
                            aes_valid_in <= 1'b1; // Trigger AES core
                        end
                    end

                    // STAT register (read-only, ignore writes)
                    6'h24: begin
                        // No write access to status
                    end

                    // DATA_OUT registers (read-only, ignore writes)
                    6'h28, 6'h2C, 6'h30, 6'h34: begin
                        // No write access to output
                    end

                    default: begin
                        // Unaligned or unmapped address
                    end
                endcase
            end

            // Update status based on AES core completion
            if (aes_valid_out) begin
                stat_reg[0] <= 1'b0;  // Clear BUSY
                stat_reg[1] <= 1'b1;  // Set DATA_READY
            end
        end
    end

    // ============================================================
    // Handshake Signal
    // ============================================================
    assign ack = we || re;

endmodule
