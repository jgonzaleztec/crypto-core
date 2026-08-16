`timescale 1ns / 1ps

module ShiftRows (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        valid_in,
    input  logic [127:0] state_in,
    output logic [127:0] state_out,
    output logic        valid_out
);

    // AES state is treated as a 4x4 byte matrix, column-major:
    // byte index:  0  4  8  12
    //              1  5  9  13
    //              2  6  10 14
    //              3  7  11 15
    //
    // ShiftRows rotates each row left by its row number:
    //   row 0: no shift   -> bytes  0,  4,  8, 12
    //   row 1: shift << 1 -> bytes  5,  9, 13,  3
    //   row 2: shift << 2 -> bytes 10, 14,  2,  6
    //   row 3: shift << 3 -> bytes 15,  3,  7, 11
    //
    // Output packed as column-major (matching AES convention):
    //   col0: s[0],  s[5],  s[10], s[15]
    //   col1: s[4],  s[9],  s[14], s[3]
    //   col2: s[8],  s[13], s[2],  s[7]
    //   col3: s[12], s[1],  s[6],  s[11]

    // Helper function: extract byte i from 128-bit state (byte 0 = MSB)
    `define BYTE(s, i) s[127 - (i)*8 -: 8]

    assign state_out = {
        `BYTE(state_in,  0), `BYTE(state_in,  5), `BYTE(state_in, 10), `BYTE(state_in, 15),
        `BYTE(state_in,  4), `BYTE(state_in,  9), `BYTE(state_in, 14), `BYTE(state_in,  3),
        `BYTE(state_in,  8), `BYTE(state_in, 13), `BYTE(state_in,  2), `BYTE(state_in,  7),
        `BYTE(state_in, 12), `BYTE(state_in,  1), `BYTE(state_in,  6), `BYTE(state_in, 11)
    };

    // Register valid signal (1-cycle latency, matching SubBytes)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            valid_out <= 1'b0;
        else
            valid_out <= valid_in;
    end

endmodule