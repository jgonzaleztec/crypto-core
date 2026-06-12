`timescale 1ns / 1ps

module soc_top (
    input logic clk,
    input logic reset  // Active high reset for the processor
);

    // ============================================================
    // System Bus Signals
    // ============================================================
    logic [31:0] data_addr;
    logic [31:0] data_wdata;
    logic [31:0] data_rdata;
    logic        data_we;
    logic        data_re;
    logic        zero_flag;

    // ============================================================
    // Address Decoding (Memory Map)
    // ============================================================
    // Map AES core base to 0x4000_0000 (bits 31 to 8 match 0x400000)
    logic aes_sel;
    assign aes_sel = (data_addr[31:8] == 24'h4000_00);

    logic aes_we;
    logic aes_re;
    assign aes_we = data_we && aes_sel;
    assign aes_re = data_re && aes_sel;

    logic [31:0] aes_rdata;
    logic        aes_ack;

    // Read Data Mux 
    // (If you add RAM later, it would be added to this Mux)
    assign data_rdata = aes_sel ? aes_rdata : 32'h0000_0000;

    // ============================================================
    // Reset Logic
    // ============================================================
    // RISC-V uses active-high reset, AES uses active-low.
    logic rst_n;
    assign rst_n = ~reset;

    // ============================================================
    // RISC-V Processor Instantiation
    // ============================================================
    PROCESSOR u_processor (
        .clock      (clk),
        .reset      (reset),
        .zero       (zero_flag),
        
        // Data Memory Bus
        .data_addr  (data_addr),
        .data_wdata (data_wdata),
        .data_rdata (data_rdata),
        .data_we    (data_we),
        .data_re    (data_re)
    );

    // ============================================================
    // AES-128 Accelerator Instantiation
    // ============================================================
    AES128RegisterInterface #(
        .ADDR_WIDTH(6),
        .DATA_WIDTH(32)
    ) u_aes_mmio (
        .clk    (clk),
        .rst_n  (rst_n),
        
        // Connect bottom 6 bits of address for the register map
        .addr   (data_addr[5:0]),
        .wdata  (data_wdata),
        .rdata  (aes_rdata),
        .we     (aes_we),
        .re     (aes_re),
        .ack    (aes_ack)
    );

endmodule
