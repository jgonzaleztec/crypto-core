`timescale 1ns / 1ps

module AESDatapath (
    input  logic         clk,
    input  logic         rst_n,
    input  logic         valid_in,

    // Data
    input  logic [127:0] state_in,
    input  logic [127:0] round_key,
    output logic [127:0] state_out,
    output logic         valid_out,

    // Stage enables (match Python flags)
    input  logic         use_subbytes,
    input  logic         use_shiftrows,
    input  logic         use_mixcolumns

);

    // -------------------------------------------------------
    // Inter-stage wires
    // -------------------------------------------------------
    logic [127:0] sb_out;    // SubBytes  -> ShiftRows
    logic [127:0] sr_out;    // ShiftRows -> MixColumns
    logic [127:0] mc_out;    // MixColumns -> AddRoundKey

    // -------------------------------------------------------
    // Stage outputs with bypass muxes
    // Each stage: if disabled, pass input through unchanged
    // -------------------------------------------------------

    // Stage 1: SubBytes (optional)
    logic [127:0] sb_raw;

    SubBytes u_subbytes (
        .clk      (clk),
        .rst_n    (rst_n),
        .valid_in (valid_in),
        .state_in (state_in),
        .state_out(sb_raw),
        .valid_out()           // unused — we track valid separately
    );

    assign sb_out = use_subbytes ? sb_raw : state_in;

    // Stage 2: ShiftRows (optional)
    logic [127:0] sr_raw;

    ShiftRows u_shiftrows (
        .clk      (clk),
        .rst_n    (rst_n),
        .valid_in (valid_in),
        .state_in (sb_out),
        .state_out(sr_raw),
        .valid_out()
    );

    assign sr_out = use_shiftrows ? sr_raw : sb_out;

    // Stage 3: MixColumns (optional)
    logic [127:0] mc_raw;

    MixColumns u_mixcolumns (
        .clk      (clk),
        .rst_n    (rst_n),
        .valid_in (valid_in),
        .state_in (sr_out),
        .state_out(mc_raw),
        .valid_out()
    );

    assign mc_out = use_mixcolumns ? mc_raw : sr_out;

    // Stage 4: AddRoundKey (always active)
    AddRoundKey u_addroundkey (
        .clk      (clk),
        .rst_n    (rst_n),
        .valid_in (valid_in),
        .state_in (mc_out),
        .round_key(round_key),
        .state_out(state_out),
        .valid_out(valid_out)   // top-level valid comes from last stage
    );
	 

endmodule