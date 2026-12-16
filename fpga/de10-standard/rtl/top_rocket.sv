// ---------------------------------------------------------------------------
// top_rocket.sv -- CryptoSoCConfig (Rocket + AES-128) on the DE10-Standard
//
// ChipTop is the Chipyard-generated SoC, unchanged. The board side provides:
//   - aux_sys: PLL (CLOCK_50 -> 35 MHz) and a JTAG UART
//   - main memory at 0x8000_0000, preloaded with the firmware (rocket_ram.mif):
//       HAS_MEM_PORT defined (gen/files.qsf, from gen-rtl.sh): axi4_ram, 64 KB
//                    on the axi4_mem port;
//       otherwise:   the SoC's own scratchpad, whose SRAM macro gen-rtl.sh
//                    replaces with rtl/scratchpad_mem.sv to preload it.
//   - axi4_err:  DECERR for the unused axi4_mmio port (0x6000_0000)
//   - uart_jtag_bridge: SoC UART <-> JTAG UART (read with juart-terminal)
//   - custom_boot = 1: on reset the SoC writes 0x8000_0000 to its boot address
//     register and raises MSIP, so the boot ROM jumps straight to the firmware.
// JTAG debug and serial-TL are tied off. The SoC TXD is also driven on GPIO[1]
// (and RXD read from GPIO[0], when the JTAG bridge is idle) for a USB-UART adapter.
//
// LEDR[0]: heartbeat (35 MHz / 2^24, ~2 Hz)   LEDR[1]: SoC in reset
// LEDR[2]: UART activity (stretched)          LEDR[3]: PLL locked
// ---------------------------------------------------------------------------
`default_nettype none

module top_rocket (
    input  wire       CLOCK_50,
    input  wire [0:0] KEY,           // KEY[0] = reset (active low)
    output wire [9:0] LEDR,
    input  wire       UART_RXD,      // GPIO[0]
    output wire       UART_TXD       // GPIO[1]
);
    // ---- Power-on reset in the 50 MHz domain ----
    logic [16:0] por_cnt = '0;
    always_ff @(posedge CLOCK_50)
        if (!por_cnt[16]) por_cnt <= por_cnt + 17'd1;
    wire board_rst_n = por_cnt[16] & KEY[0];

    // ---- PLL + JTAG UART ----
    wire        sys_clk, pll_locked;
    wire        jt_cs, jt_addr, jt_rd_n, jt_wr_n, jt_wait;
    wire [31:0] jt_wdata, jt_rdata;

    aux_sys u_aux (
        .clk_clk           (CLOCK_50),
        .reset_reset_n     (board_rst_n),
        .sys_clk_clk       (sys_clk),
        .pll_locked_export (pll_locked),
        .juart_chipselect  (jt_cs),
        .juart_address     (jt_addr),
        .juart_read_n      (jt_rd_n),
        .juart_readdata    (jt_rdata),
        .juart_write_n     (jt_wr_n),
        .juart_writedata   (jt_wdata),
        .juart_waitrequest (jt_wait)
    );

    // ---- Reset synchronized to the SoC clock ----
    logic [3:0] rst_sync = '1;
    always_ff @(posedge sys_clk or negedge board_rst_n)
        if (!board_rst_n)     rst_sync <= '1;
        else if (!pll_locked) rst_sync <= '1;
        else                  rst_sync <= {rst_sync[2:0], 1'b0};
    wire rst = rst_sync[3];

    // ---- SoC ----
    wire mem_clk, mmio_clk;
    wire soc_txd, soc_rxd;

`ifdef HAS_MEM_PORT
    // axi4_mem
    wire        m_aw_ready, m_aw_valid; wire [3:0] m_aw_id; wire [31:0] m_aw_addr;
    wire [7:0]  m_aw_len;  wire [2:0] m_aw_size; wire [1:0] m_aw_burst;
    wire        m_w_ready, m_w_valid, m_w_last; wire [63:0] m_w_data; wire [7:0] m_w_strb;
    wire        m_b_ready, m_b_valid; wire [3:0] m_b_id; wire [1:0] m_b_resp;
    wire        m_ar_ready, m_ar_valid; wire [3:0] m_ar_id; wire [31:0] m_ar_addr;
    wire [7:0]  m_ar_len;  wire [2:0] m_ar_size; wire [1:0] m_ar_burst;
    wire        m_r_ready, m_r_valid, m_r_last; wire [3:0] m_r_id; wire [63:0] m_r_data; wire [1:0] m_r_resp;
`endif
    // axi4_mmio
    wire        p_aw_ready, p_aw_valid; wire [3:0] p_aw_id;
    wire        p_w_ready, p_w_valid, p_w_last;
    wire        p_b_ready, p_b_valid; wire [3:0] p_b_id; wire [1:0] p_b_resp;
    wire        p_ar_ready, p_ar_valid; wire [3:0] p_ar_id; wire [7:0] p_ar_len;
    wire        p_r_ready, p_r_valid, p_r_last; wire [3:0] p_r_id; wire [63:0] p_r_data; wire [1:0] p_r_resp;

    ChipTop u_soc (
        .clock_uncore                    (sys_clk),
        .reset_io                        (rst),
        .custom_boot                     (1'b1),
        .uart_0_txd                      (soc_txd),
        .uart_0_rxd                      (soc_rxd),
        .clock_tap                       (),
        // JTAG debug: tied off
        .jtag_TCK (1'b0), .jtag_TMS (1'b1), .jtag_TDI (1'b1), .jtag_TDO (), .jtag_reset (1'b1),
        // serial-TL: tied off
        .serial_tl_0_in_ready     (),
        .serial_tl_0_in_valid     (1'b0),
        .serial_tl_0_in_bits_phit (32'h0),
        .serial_tl_0_out_ready    (1'b0),
        .serial_tl_0_out_valid    (),
        .serial_tl_0_out_bits_phit(),
        .serial_tl_0_clock_in     (1'b0),
        // main memory
`ifdef HAS_MEM_PORT
        .axi4_mem_0_clock               (mem_clk),
        .axi4_mem_0_bits_aw_ready       (m_aw_ready),
        .axi4_mem_0_bits_aw_valid       (m_aw_valid),
        .axi4_mem_0_bits_aw_bits_id     (m_aw_id),
        .axi4_mem_0_bits_aw_bits_addr   (m_aw_addr),
        .axi4_mem_0_bits_aw_bits_len    (m_aw_len),
        .axi4_mem_0_bits_aw_bits_size   (m_aw_size),
        .axi4_mem_0_bits_aw_bits_burst  (m_aw_burst),
        .axi4_mem_0_bits_aw_bits_lock   (),
        .axi4_mem_0_bits_aw_bits_cache  (),
        .axi4_mem_0_bits_aw_bits_prot   (),
        .axi4_mem_0_bits_aw_bits_qos    (),
        .axi4_mem_0_bits_w_ready        (m_w_ready),
        .axi4_mem_0_bits_w_valid        (m_w_valid),
        .axi4_mem_0_bits_w_bits_data    (m_w_data),
        .axi4_mem_0_bits_w_bits_strb    (m_w_strb),
        .axi4_mem_0_bits_w_bits_last    (m_w_last),
        .axi4_mem_0_bits_b_ready        (m_b_ready),
        .axi4_mem_0_bits_b_valid        (m_b_valid),
        .axi4_mem_0_bits_b_bits_id      (m_b_id),
        .axi4_mem_0_bits_b_bits_resp    (m_b_resp),
        .axi4_mem_0_bits_ar_ready       (m_ar_ready),
        .axi4_mem_0_bits_ar_valid       (m_ar_valid),
        .axi4_mem_0_bits_ar_bits_id     (m_ar_id),
        .axi4_mem_0_bits_ar_bits_addr   (m_ar_addr),
        .axi4_mem_0_bits_ar_bits_len    (m_ar_len),
        .axi4_mem_0_bits_ar_bits_size   (m_ar_size),
        .axi4_mem_0_bits_ar_bits_burst  (m_ar_burst),
        .axi4_mem_0_bits_ar_bits_lock   (),
        .axi4_mem_0_bits_ar_bits_cache  (),
        .axi4_mem_0_bits_ar_bits_prot   (),
        .axi4_mem_0_bits_ar_bits_qos    (),
        .axi4_mem_0_bits_r_ready        (m_r_ready),
        .axi4_mem_0_bits_r_valid        (m_r_valid),
        .axi4_mem_0_bits_r_bits_id      (m_r_id),
        .axi4_mem_0_bits_r_bits_data    (m_r_data),
        .axi4_mem_0_bits_r_bits_resp    (m_r_resp),
        .axi4_mem_0_bits_r_bits_last    (m_r_last),
`endif
        // external MMIO: nothing attached
        .axi4_mmio_0_clock              (mmio_clk),
        .axi4_mmio_0_bits_aw_ready      (p_aw_ready),
        .axi4_mmio_0_bits_aw_valid      (p_aw_valid),
        .axi4_mmio_0_bits_aw_bits_id    (p_aw_id),
        .axi4_mmio_0_bits_aw_bits_addr  (),
        .axi4_mmio_0_bits_aw_bits_len   (),
        .axi4_mmio_0_bits_aw_bits_size  (),
        .axi4_mmio_0_bits_aw_bits_burst (),
        .axi4_mmio_0_bits_aw_bits_lock  (),
        .axi4_mmio_0_bits_aw_bits_cache (),
        .axi4_mmio_0_bits_aw_bits_prot  (),
        .axi4_mmio_0_bits_aw_bits_qos   (),
        .axi4_mmio_0_bits_w_ready       (p_w_ready),
        .axi4_mmio_0_bits_w_valid       (p_w_valid),
        .axi4_mmio_0_bits_w_bits_data   (),
        .axi4_mmio_0_bits_w_bits_strb   (),
        .axi4_mmio_0_bits_w_bits_last   (p_w_last),
        .axi4_mmio_0_bits_b_ready       (p_b_ready),
        .axi4_mmio_0_bits_b_valid       (p_b_valid),
        .axi4_mmio_0_bits_b_bits_id     (p_b_id),
        .axi4_mmio_0_bits_b_bits_resp   (p_b_resp),
        .axi4_mmio_0_bits_ar_ready      (p_ar_ready),
        .axi4_mmio_0_bits_ar_valid      (p_ar_valid),
        .axi4_mmio_0_bits_ar_bits_id    (p_ar_id),
        .axi4_mmio_0_bits_ar_bits_addr  (),
        .axi4_mmio_0_bits_ar_bits_len   (p_ar_len),
        .axi4_mmio_0_bits_ar_bits_size  (),
        .axi4_mmio_0_bits_ar_bits_burst (),
        .axi4_mmio_0_bits_ar_bits_lock  (),
        .axi4_mmio_0_bits_ar_bits_cache (),
        .axi4_mmio_0_bits_ar_bits_prot  (),
        .axi4_mmio_0_bits_ar_bits_qos   (),
        .axi4_mmio_0_bits_r_ready       (p_r_ready),
        .axi4_mmio_0_bits_r_valid       (p_r_valid),
        .axi4_mmio_0_bits_r_bits_id     (p_r_id),
        .axi4_mmio_0_bits_r_bits_data   (p_r_data),
        .axi4_mmio_0_bits_r_bits_resp   (p_r_resp),
        .axi4_mmio_0_bits_r_bits_last   (p_r_last)
    );

`ifdef HAS_MEM_PORT
    axi4_ram #(.ADDR_BITS(16), .INIT_FILE("rocket_ram.hex"), .INIT_MIF("rocket_ram.mif")) u_ram (
        .clk (mem_clk), .rst (rst),
        .aw_valid (m_aw_valid), .aw_ready (m_aw_ready), .aw_id (m_aw_id),
        .aw_addr (m_aw_addr), .aw_len (m_aw_len),
        .w_valid (m_w_valid), .w_ready (m_w_ready), .w_data (m_w_data),
        .w_strb (m_w_strb), .w_last (m_w_last),
        .b_valid (m_b_valid), .b_ready (m_b_ready), .b_id (m_b_id), .b_resp (m_b_resp),
        .ar_valid (m_ar_valid), .ar_ready (m_ar_ready), .ar_id (m_ar_id),
        .ar_addr (m_ar_addr), .ar_len (m_ar_len),
        .r_valid (m_r_valid), .r_ready (m_r_ready), .r_id (m_r_id),
        .r_data (m_r_data), .r_resp (m_r_resp), .r_last (m_r_last)
    );
`endif

    axi4_err u_mmio (
        .clk (mmio_clk), .rst (rst),
        .aw_valid (p_aw_valid), .aw_ready (p_aw_ready), .aw_id (p_aw_id),
        .w_valid (p_w_valid), .w_ready (p_w_ready), .w_last (p_w_last),
        .b_valid (p_b_valid), .b_ready (p_b_ready), .b_id (p_b_id), .b_resp (p_b_resp),
        .ar_valid (p_ar_valid), .ar_ready (p_ar_ready), .ar_id (p_ar_id), .ar_len (p_ar_len),
        .r_valid (p_r_valid), .r_ready (p_r_ready), .r_id (p_r_id),
        .r_data (p_r_data), .r_resp (p_r_resp), .r_last (p_r_last)
    );

    // ---- UART: JTAG bridge, plus GPIO for an external adapter ----
    wire bridge_rxd, uart_act;
    uart_jtag_bridge #(.CLKS_PER_BIT(304)) u_bridge (
        .clk (sys_clk), .rst (rst),
        .soc_txd (soc_txd), .soc_rxd (bridge_rxd),
        .av_chipselect (jt_cs), .av_address (jt_addr), .av_read_n (jt_rd_n),
        .av_write_n (jt_wr_n), .av_writedata (jt_wdata),
        .av_readdata (jt_rdata), .av_waitrequest (jt_wait),
        .rx_activity (uart_act)
    );
    logic [1:0] gpio_rxd_sync;
    always_ff @(posedge sys_clk) gpio_rxd_sync <= {gpio_rxd_sync[0], UART_RXD};
    // Idle line is high: the two sources are ANDed, so either one can talk.
    assign soc_rxd  = bridge_rxd & gpio_rxd_sync[1];
    assign UART_TXD = soc_txd;

    // ---- LEDs ----
    logic [23:0] hb;
    logic [21:0] act_cnt;
    always_ff @(posedge sys_clk) begin
        hb <= hb + 1'b1;
        if (uart_act)          act_cnt <= '1;
        else if (act_cnt != 0) act_cnt <= act_cnt - 1'b1;
    end
    assign LEDR[0]   = hb[23];
    assign LEDR[1]   = rst;
    assign LEDR[2]   = (act_cnt != 0);
    assign LEDR[3]   = pll_locked;
    assign LEDR[9:4] = '0;
endmodule

`default_nettype wire
