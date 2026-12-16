// tb_uart_jtag_bridge.sv -- uart_jtag_bridge against a model of the JTAG UART
// agent: SoC -> host bytes, host -> SoC bytes while the host is not reading
// (no room in the JTAG TX FIFO must not starve the input), and draining of the
// pending output afterwards. Run with tb/run.sh (Icarus Verilog).
`timescale 1ns/1ps
module tb;
  localparam int CPB = 8;
  logic clk = 0, rst = 1; always #5 clk = ~clk;
  logic soc_txd = 1; wire soc_rxd;
  wire av_cs, av_addr, av_rd_n, av_wr_n; wire [31:0] av_wdata; logic [31:0] av_rdata; wire act;
  uart_jtag_bridge #(.CLKS_PER_BIT(CPB)) dut (.clk, .rst, .soc_txd, .soc_rxd,
    .av_chipselect(av_cs), .av_address(av_addr), .av_read_n(av_rd_n), .av_write_n(av_wr_n),
    .av_writedata(av_wdata), .av_readdata(av_rdata), .av_waitrequest(1'b0), .rx_activity(act));

  // JTAG UART agent model: CONTROL (addr 1) -> WSPACE in [31:16]; DATA (addr 0)
  // read -> RVALID (bit 15) + byte; DATA write -> byte to the host.
  int wspace = 64; byte host_in[$]; byte host_out[$];
  always_comb begin
    if (av_addr) av_rdata = {16'(wspace), 16'h0};
    else         av_rdata = (host_in.size() > 0) ? {16'h0, 1'b1, 7'h0, host_in[0]} : 32'h0;
  end
  always @(posedge clk) begin
    if (av_cs && !av_rd_n && !av_addr && host_in.size() > 0) void'(host_in.pop_front());
    if (av_cs && !av_wr_n) begin host_out.push_back(av_wdata[7:0]); end
  end

  task automatic soc_send(input byte b);
    soc_txd = 0; repeat (CPB) @(posedge clk);
    for (int i = 0; i < 8; i++) begin soc_txd = b[i]; repeat (CPB) @(posedge clk); end
    soc_txd = 1; repeat (CPB) @(posedge clk);
  endtask

  // Decode soc_rxd (bridge -> SoC)
  byte soc_got[$];
  initial forever begin
    byte b;
    @(negedge soc_rxd);
    repeat (CPB + CPB/2) @(posedge clk);
    for (int i = 0; i < 8; i++) begin b[i] = soc_rxd; repeat (CPB) @(posedge clk); end
    soc_got.push_back(b);
  end

  int errors = 0;
  initial begin
    repeat (5) @(posedge clk); rst = 0;
    // 1) SoC -> host with room
    soc_send(8'h48); soc_send(8'h49);
    repeat (200) @(posedge clk);
    if (host_out.size() != 2 || host_out[0] != 8'h48 || host_out[1] != 8'h49) begin $display("FAIL 1: out_size=%0d", host_out.size()); errors++; end
    // 2) host stops reading (no room), SoC keeps sending, host sends input
    wspace = 0;
    soc_send(8'h41); soc_send(8'h42);
    host_in.push_back(8'h5A); host_in.push_back(8'hA5);
    repeat (40 * CPB) @(posedge clk);
    if (soc_got.size() != 2 || soc_got[0] != 8'h5A || soc_got[1] != 8'hA5) begin $display("FAIL 2: input starved, soc_got_size=%0d", soc_got.size()); errors++; end
    if (host_out.size() != 2) begin $display("FAIL 2b: wrote without room"); errors++; end
    // 3) room again: pending output drains in order
    wspace = 64;
    repeat (200) @(posedge clk);
    if (host_out.size() != 4 || host_out[2] != 8'h41 || host_out[3] != 8'h42) begin $display("FAIL 3: out_size=%0d", host_out.size()); errors++; end
    if (errors == 0) $display("PASS"); else $display("FAILED (%0d)", errors);
    $finish;
  end
endmodule
