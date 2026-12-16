// ---------------------------------------------------------------------------
// scratchpad_mem.sv -- preloadable replacement for the scratchpad's SRAM macro
//
// When the SoC's main memory is the Chipyard scratchpad (no memory port),
// gen-rtl.sh replaces the generated macro (mem_ext, split into one module per
// byte lane, all instances of the same module, so a .mif could not give each
// lane its own contents) with a thin wrapper around this module: one 64-bit
// M10K memory with byte enables, preloaded with the firmware like axi4_ram.
//
// Behavior of the generated macro (single port): a write stores the bytes
// whose mask bit is set; a read returns the word one cycle later and holds it
// until the next read.
// ---------------------------------------------------------------------------
`default_nettype none

module scratchpad_mem #(
    parameter int    ADDR_BITS = 14,         // words of 64 bits: 2^14 = 128 KB
    parameter string INIT_FILE = "",         // simulation: $readmemh, 64-bit words
    parameter string INIT_MIF  = ""          // synthesis: Quartus .mif
) (
    input  wire                 clk,
    input  wire [ADDR_BITS-1:0] addr,
    input  wire                 en,
    input  wire                 wmode,
    input  wire [7:0]           wmask,
    input  wire [63:0]          wdata,
    output logic [63:0]         rdata
);
    localparam int WORDS = 1 << ADDR_BITS;

    // Byte enables unrolled: with a for loop Quartus builds flip-flops
    // instead of block RAM (see axi4_ram.sv).
`ifdef SYNTHESIS
    (* ram_init_file = INIT_MIF *) logic [7:0][7:0] mem [0:WORDS-1];
`else
    logic [7:0][7:0] mem [0:WORDS-1];
    initial if (INIT_FILE != "") $readmemh(INIT_FILE, mem);
`endif

    always_ff @(posedge clk) begin
        if (en && wmode) begin
            if (wmask[0]) mem[addr][0] <= wdata[7:0];
            if (wmask[1]) mem[addr][1] <= wdata[15:8];
            if (wmask[2]) mem[addr][2] <= wdata[23:16];
            if (wmask[3]) mem[addr][3] <= wdata[31:24];
            if (wmask[4]) mem[addr][4] <= wdata[39:32];
            if (wmask[5]) mem[addr][5] <= wdata[47:40];
            if (wmask[6]) mem[addr][6] <= wdata[55:48];
            if (wmask[7]) mem[addr][7] <= wdata[63:56];
        end
        if (en && !wmode)
            rdata <= mem[addr];
    end
endmodule

`default_nettype wire
