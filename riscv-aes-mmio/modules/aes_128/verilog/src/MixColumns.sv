`timescale 1ns / 1ps

module MixColumns (
    input  logic         clk,
    input  logic         rst_n,
    input  logic         valid_in,
    input  logic [127:0] state_in,
    output logic [127:0] state_out,
    output logic         valid_out
);

    // -------------------------------------------------------
    // xtime: multiply by 2 in GF(2^8) with AES polynomial
    // If MSB set: shift left and XOR with 0x1B
    // -------------------------------------------------------
    function automatic [7:0] xtime(input [7:0] a);
        xtime = (a[7]) ? ((a << 1) ^ 8'h1B) : (a << 1);
    endfunction

    // -------------------------------------------------------
    // mix_col: MixColumns on one 32-bit column
    // AES GF(2^8) matrix multiplication:
    //   out[0] = 2*a0 ^ 3*a1 ^   a2 ^   a3
    //   out[1] =   a0 ^ 2*a1 ^ 3*a2 ^   a3
    //   out[2] =   a0 ^   a1 ^ 2*a2 ^ 3*a3
    //   out[3] = 3*a0 ^   a1 ^   a2 ^ 2*a3
    // where 3*x = xtime(x) ^ x
    // -------------------------------------------------------
    function automatic [31:0] mix_col(input [31:0] col);
        logic [7:0] a0, a1, a2, a3;
        logic [7:0] b0, b1, b2, b3;

        a0 = col[31:24];
        a1 = col[23:16];
        a2 = col[15: 8];
        a3 = col[ 7: 0];

        b0 = xtime(a0);
        b1 = xtime(a1);
        b2 = xtime(a2);
        b3 = xtime(a3);

        mix_col[31:24] = b0 ^ a1 ^ b1 ^ a2 ^ a3;   // 2a0 ^ 3a1 ^ a2  ^ a3
        mix_col[23:16] = a0 ^ b1 ^ a2 ^ b2 ^ a3;   // a0  ^ 2a1 ^ 3a2 ^ a3  (NOTE: fixed vs Python)
        mix_col[15: 8] = a0 ^ a1 ^ b2 ^ a3 ^ b3;   // a0  ^ a1  ^ 2a2 ^ 3a3
        mix_col[ 7: 0] = b0 ^ a0 ^ a1 ^ a2 ^ b3;   // 3a0 ^ a1  ^ a2  ^ 2a3
    endfunction

    // -------------------------------------------------------
    // Combinational: apply mix_col to all 4 columns in parallel
    // Column packing matches SubBytes/ShiftRows convention:
    //   col0 = state_in[127:96]
    //   col1 = state_in[ 95:64]
    //   col2 = state_in[ 63:32]
    //   col3 = state_in[ 31: 0]
    // -------------------------------------------------------
    assign state_out = {
        mix_col(state_in[127:96]),
        mix_col(state_in[ 95:64]),
        mix_col(state_in[ 63:32]),
        mix_col(state_in[ 31: 0])
    };

    // -------------------------------------------------------
    // Registered valid (1-cycle latency, consistent with
    // SubBytes and ShiftRows)
    // -------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            valid_out <= 1'b0;
        else
            valid_out <= valid_in;
    end

endmodule