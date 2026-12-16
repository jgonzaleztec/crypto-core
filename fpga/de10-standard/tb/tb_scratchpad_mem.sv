// tb_scratchpad_mem.sv -- scratchpad_mem: preload, masked writes, read latency
// and hold. Run with tb/run.sh (Icarus Verilog).
`timescale 1ns/1ps
module tb;
  logic clk = 0; always #5 clk = ~clk;
  logic [11:0] addr = 0; logic en = 0, wmode = 0; logic [7:0] wmask = 0; logic [63:0] wdata = 0;
  wire [63:0] rdata;
  scratchpad_mem #(.ADDR_BITS(12), .INIT_FILE("tb_axi4_ram_init.hex")) dut (.clk, .addr, .en, .wmode, .wmask, .wdata, .rdata);
  int errors = 0;
  task automatic rd(input [11:0] a, input [63:0] exp);
    @(negedge clk) begin addr = a; en = 1; wmode = 0; end
    @(negedge clk) en = 0;
    if (rdata !== exp) begin $display("FAIL read %h: %h, expected %h", a, rdata, exp); errors++; end
  endtask
  task automatic wr(input [11:0] a, input [7:0] m, input [63:0] d);
    @(negedge clk) begin addr = a; en = 1; wmode = 1; wmask = m; wdata = d; end
    @(negedge clk) begin en = 0; wmode = 0; end
  endtask
  initial begin
    rd(0, 64'h1122334455667788);                     // preload
    rd(1, 64'haabbccddeeff0011);
    wr(0, 8'b0000_0101, 64'hffffffffffffffff);       // bytes 0 and 2
    rd(0, 64'h11223344_55ff77ff);
    wr(5, 8'hff, 64'h0123456789abcdef);
    rd(5, 64'h0123456789abcdef);
    @(negedge clk); @(negedge clk);                  // idle: rdata holds
    if (rdata !== 64'h0123456789abcdef) begin $display("FAIL hold"); errors++; end
    if (errors == 0) $display("PASS"); else $display("FAILED (%0d)", errors);
    $finish;
  end
endmodule
