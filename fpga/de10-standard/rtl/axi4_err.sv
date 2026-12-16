// ---------------------------------------------------------------------------
// axi4_err.sv -- AXI4 subordinate that answers every access with DECERR
//
// Terminates ChipTop's axi4_mmio port (0x6000_0000-0x7FFF_FFFF): nothing is
// attached there on this board, and an access must still complete instead
// of hanging the core.
// ---------------------------------------------------------------------------
`default_nettype none

module axi4_err #(
    parameter int ID_W = 4
) (
    input  wire              clk,
    input  wire              rst,

    input  wire              aw_valid,
    output logic             aw_ready,
    input  wire  [ID_W-1:0]  aw_id,
    input  wire              w_valid,
    output logic             w_ready,
    input  wire              w_last,
    output logic             b_valid,
    input  wire              b_ready,
    output logic [ID_W-1:0]  b_id,
    output logic [1:0]       b_resp,

    input  wire              ar_valid,
    output logic             ar_ready,
    input  wire  [ID_W-1:0]  ar_id,
    input  wire  [7:0]       ar_len,
    output logic             r_valid,
    input  wire              r_ready,
    output logic [ID_W-1:0]  r_id,
    output logic [63:0]      r_data,
    output logic [1:0]       r_resp,
    output logic             r_last
);
    typedef enum logic [1:0] {IDLE, WR, WR_RESP, RD} state_t;
    state_t          state;
    logic [ID_W-1:0] id;
    logic [7:0]      len, beat;

    assign aw_ready = (state == IDLE);
    assign ar_ready = (state == IDLE) && !aw_valid;
    assign w_ready  = (state == WR);
    assign b_valid  = (state == WR_RESP);
    assign b_id     = id;
    assign b_resp   = 2'b11;                  // DECERR
    assign r_valid  = (state == RD);
    assign r_id     = id;
    assign r_data   = '0;
    assign r_resp   = 2'b11;
    assign r_last   = (beat == len);

    always_ff @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            id    <= '0;
            len   <= '0;
            beat  <= '0;
        end else begin
            case (state)
                IDLE:
                    if (aw_valid)      begin id <= aw_id; state <= WR; end
                    else if (ar_valid) begin id <= ar_id; len <= ar_len; beat <= '0; state <= RD; end
                WR:      if (w_valid && w_last) state <= WR_RESP;
                WR_RESP: if (b_ready) state <= IDLE;
                RD:      if (r_ready) begin
                             if (r_last) state <= IDLE;
                             else        beat <= beat + 1'b1;
                         end
                default: state <= IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
