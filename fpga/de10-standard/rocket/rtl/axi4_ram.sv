// ---------------------------------------------------------------------------
// axi4_ram.sv -- AXI4 subordinate backed by on-chip RAM (M10K)
//
// Main memory for ChipTop's axi4_mem port (0x8000_0000). 64-bit data, INCR
// bursts (what TLToAXI4 issues), one transaction at a time. Address bits
// above ADDR_BITS are ignored, so the RAM aliases across the 256 MB window.
// Initial contents: in synthesis (SYNTHESIS defined) from INIT_MIF through the
// ram_init_file attribute, so quartus_cdb --update_mif can swap the firmware
// without a re-fit (it ignores $readmemh files and reuses its db/ copy).
// In simulation from INIT_FILE ($readmemh, one 64-bit word per line).
// Throughput: one write beat per cycle, one read beat every two cycles.
// ---------------------------------------------------------------------------
`default_nettype none

module axi4_ram #(
    parameter int    ADDR_BITS = 18,          // 2^18 B = 256 KB
    parameter int    ID_W      = 4,
    parameter        INIT_FILE = "",          // simulation: $readmemh file
    parameter        INIT_MIF  = ""           // synthesis: .mif file
) (
    input  wire              clk,
    input  wire              rst,             // active high

    input  wire              aw_valid,
    output logic             aw_ready,
    input  wire  [ID_W-1:0]  aw_id,
    input  wire  [31:0]      aw_addr,
    input  wire  [7:0]       aw_len,

    input  wire              w_valid,
    output logic             w_ready,
    input  wire  [63:0]      w_data,
    input  wire  [7:0]       w_strb,
    input  wire              w_last,

    output logic             b_valid,
    input  wire              b_ready,
    output logic [ID_W-1:0]  b_id,
    output logic [1:0]       b_resp,

    input  wire              ar_valid,
    output logic             ar_ready,
    input  wire  [ID_W-1:0]  ar_id,
    input  wire  [31:0]      ar_addr,
    input  wire  [7:0]       ar_len,

    output logic             r_valid,
    input  wire              r_ready,
    output logic [ID_W-1:0]  r_id,
    output logic [63:0]      r_data,
    output logic [1:0]       r_resp,
    output logic             r_last
);
    localparam int WA    = ADDR_BITS - 3;     // word address bits
    localparam int WORDS = 1 << WA;

    // ---- RAM with byte enables (Quartus template: packed bytes) ----
    // Keep the byte enables unrolled: Quartus 25.1 silently refuses to infer
    // block RAM when they are written as a for loop, and builds flip-flops.
`ifdef SYNTHESIS
    (* ram_init_file = INIT_MIF *) logic [7:0][7:0] mem [0:WORDS-1];
`else
    logic [7:0][7:0] mem [0:WORDS-1];
    initial if (INIT_FILE != "") $readmemh(INIT_FILE, mem);
`endif

    logic [WA-1:0]  ram_addr;
    logic           ram_we;
    logic [7:0]     ram_be;
    logic [63:0]    ram_q;

    always_ff @(posedge clk) begin
        if (ram_we) begin
            if (ram_be[0]) mem[ram_addr][0] <= w_data[7:0];
            if (ram_be[1]) mem[ram_addr][1] <= w_data[15:8];
            if (ram_be[2]) mem[ram_addr][2] <= w_data[23:16];
            if (ram_be[3]) mem[ram_addr][3] <= w_data[31:24];
            if (ram_be[4]) mem[ram_addr][4] <= w_data[39:32];
            if (ram_be[5]) mem[ram_addr][5] <= w_data[47:40];
            if (ram_be[6]) mem[ram_addr][6] <= w_data[55:48];
            if (ram_be[7]) mem[ram_addr][7] <= w_data[63:56];
        end
        ram_q <= mem[ram_addr];
    end

    // ---- Transaction FSM ----
    typedef enum logic [2:0] {IDLE, WR, WR_RESP, RD_ADDR, RD_DATA} state_t;
    state_t          state;
    logic [WA-1:0]   addr;
    logic [7:0]      len, beat;
    logic [ID_W-1:0] id;

    assign aw_ready = (state == IDLE);
    assign ar_ready = (state == IDLE) && !aw_valid;   // writes first
    assign w_ready  = (state == WR);
    assign b_valid  = (state == WR_RESP);
    assign b_id     = id;
    assign b_resp   = 2'b00;
    assign r_valid  = (state == RD_DATA);
    assign r_id     = id;
    assign r_data   = ram_q;
    assign r_resp   = 2'b00;
    assign r_last   = (beat == len);

    assign ram_addr = addr;
    assign ram_we   = (state == WR) && w_valid;
    assign ram_be   = w_strb;

    always_ff @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            addr  <= '0;
            len   <= '0;
            beat  <= '0;
            id    <= '0;
        end else begin
            case (state)
                IDLE:
                    if (aw_valid) begin
                        addr  <= aw_addr[ADDR_BITS-1:3];
                        id    <= aw_id;
                        state <= WR;
                    end else if (ar_valid) begin
                        addr  <= ar_addr[ADDR_BITS-1:3];
                        id    <= ar_id;
                        len   <= ar_len;
                        beat  <= '0;
                        state <= RD_ADDR;
                    end
                WR:
                    if (w_valid) begin
                        addr <= addr + 1'b1;
                        if (w_last) state <= WR_RESP;
                    end
                WR_RESP:
                    if (b_ready) state <= IDLE;
                RD_ADDR:                       // ram_q is valid next cycle
                    state <= RD_DATA;
                RD_DATA:
                    if (r_ready) begin
                        if (r_last) state <= IDLE;
                        else begin
                            addr  <= addr + 1'b1;
                            beat  <= beat + 1'b1;
                            state <= RD_ADDR;
                        end
                    end
                default: state <= IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
