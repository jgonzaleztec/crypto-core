`timescale 1ns / 1ps

module AddRoundKey (
    input  logic         clk,
    input  logic         rst_n,
    input  logic         valid_in,
    input  logic [127:0] state_in,
    input  logic [127:0] round_key,
    output logic [127:0] state_out,
    output logic         valid_out
);

    // Pure combinational XOR — one gate per bit
    assign state_out = state_in ^ round_key;

    // Registered valid (1-cycle latency, consistent with
    // SubBytes, ShiftRows, and MixColumns)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            valid_out <= 1'b0;
        else
            valid_out <= valid_in;
    end

endmodule