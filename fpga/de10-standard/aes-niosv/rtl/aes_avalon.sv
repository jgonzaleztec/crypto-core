// ---------------------------------------------------------------------------
// aes_avalon.sv -- Avalon-MM agent around the AES-128 accelerator
//
// Wraps hw/aes128/rtl/AES128RegisterInterface (unchanged) so the Nios V can
// reach it through the exported Avalon-MM bridge. Register map (byte offsets
// from the bridge base, 0x1000_0000 for the CPU):
//
//   0x00-0x3C  AES128RegisterInterface (KEY0-3, DATA0-3, CTRL, STATUS, OUT0-3;
//              see docs/ARCHITECTURE.md)
//   0x80       CYCLE_LO  free-running 64-bit cycle counter, low word.
//                        Reading it latches the high word into CYCLE_HI.
//   0x84       CYCLE_HI  high word latched by the last CYCLE_LO read
//
// Reads have a fixed latency of one cycle (readdatavalid); no waitrequest.
// ---------------------------------------------------------------------------
`default_nettype none

module aes_avalon (
    input  wire         clk,
    input  wire         rst_n,
    input  wire  [7:0]  avs_address,
    input  wire         avs_read,
    input  wire         avs_write,
    input  wire  [31:0] avs_writedata,
    output logic [31:0] avs_readdata,
    output logic        avs_readdatavalid,
    output wire         avs_waitrequest
);
    assign avs_waitrequest = 1'b0;

    wire sel_aes = (avs_address[7:6] == 2'b00);

    // ---- AES accelerator, canonical RTL ----
    logic [31:0] aes_rdata;
    logic        aes_ack;   // unused: Avalon timing is fixed here

    AES128RegisterInterface u_aes (
        .clk   (clk),
        .rst_n (rst_n),
        .addr  (avs_address[5:0]),
        .wdata (avs_writedata),
        .rdata (aes_rdata),
        .we    (avs_write & sel_aes),
        .re    (avs_read  & sel_aes),
        .ack   (aes_ack)
    );

    // ---- Free-running cycle counter ----
    logic [63:0] cycles;
    logic [31:0] cycles_hi_q;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) cycles <= '0;
        else        cycles <= cycles + 64'd1;
    end

    // ---- Registered read path ----
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            avs_readdata      <= '0;
            avs_readdatavalid <= 1'b0;
            cycles_hi_q       <= '0;
        end else begin
            avs_readdatavalid <= avs_read;
            if (avs_read) begin
                if (sel_aes)
                    avs_readdata <= aes_rdata;
                else begin
                    case (avs_address)
                        8'h80: begin
                            avs_readdata <= cycles[31:0];
                            cycles_hi_q  <= cycles[63:32];
                        end
                        8'h84:   avs_readdata <= cycles_hi_q;
                        default: avs_readdata <= 32'h0;
                    endcase
                end
            end
        end
    end
endmodule

`default_nettype wire
