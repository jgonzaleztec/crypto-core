// tb_axi4_ram.sv -- axi4_ram: preload, 8-beat INCR burst, byte strobes,
// backpressure, IDs. Run with tb/run.sh (Icarus Verilog).
`timescale 1ns/1ps
module tb;
  logic clk=0, rst=1; always #5 clk=~clk;
  logic awv=0, wv=0, wl=0, bra=1, arv=0, rra=1; logic [3:0] awid=0, arid=0; logic [31:0] awa=0, ara=0;
  logic [7:0] awl=0, arl=0, ws=8'hff; logic [63:0] wd=0;
  wire awr, wr, bv, arr, rv, rl; wire [3:0] bid, rid; wire [1:0] brs, rrs; wire [63:0] rd;
  axi4_ram #(.ADDR_BITS(12), .INIT_FILE("tb_axi4_ram_init.hex")) dut(.clk, .rst,
    .aw_valid(awv),.aw_ready(awr),.aw_id(awid),.aw_addr(awa),.aw_len(awl),
    .w_valid(wv),.w_ready(wr),.w_data(wd),.w_strb(ws),.w_last(wl),
    .b_valid(bv),.b_ready(bra),.b_id(bid),.b_resp(brs),
    .ar_valid(arv),.ar_ready(arr),.ar_id(arid),.ar_addr(ara),.ar_len(arl),
    .r_valid(rv),.r_ready(rra),.r_id(rid),.r_data(rd),.r_resp(rrs),.r_last(rl));
  int errs=0;
  logic [63:0] q[16];
  task automatic rdburst(input [31:0] a, input [7:0] n, input [3:0] id);
    int k=0; @(negedge clk); ara=a; arl=n; arid=id; arv=1;
    do @(posedge clk); while(!arr); @(negedge clk); arv=0;
    begin logic done; done=0; while (!done) begin @(posedge clk); if (rv && rra) begin q[k]=rd; if (rid!==id) errs++; k++; if (rl) done=1; end end end
    if (k!=n+1) begin $display("FAIL beats %0d",k); errs++; end
  endtask
  initial begin
    repeat(3) @(negedge clk); rst=0;
    rdburst(32'h80000000, 1, 5);
    if (q[0]!==64'h1122334455667788 || q[1]!==64'haabbccddeeff0011) begin $display("FAIL init %h %h",q[0],q[1]); errs++; end
    // write burst of 8 at 0x80000040
    @(negedge clk); awa=32'h80000040; awl=7; awid=3; awv=1;
    do @(posedge clk); while(!awr); @(negedge clk); awv=0;
    for (int i=0;i<8;i++) begin wd=64'h1000+i; ws=8'hff; wl=(i==7); wv=1; do @(posedge clk); while(!wr); @(negedge clk); end
    wv=0; wl=0;
    do @(posedge clk); while(!bv); if (bid!==3) errs++;
    // partial write: byte 0 only of word at 0x80000048
    @(negedge clk); awa=32'h80000048; awl=0; awid=1; awv=1; do @(posedge clk); while(!awr); @(negedge clk); awv=0;
    wd=64'hffffffffffffffAB; ws=8'h01; wl=1; wv=1; do @(posedge clk); while(!wr); @(negedge clk); wv=0; wl=0;
    do @(posedge clk); while(!bv);
    rra=0; fork begin repeat(7) @(negedge clk); rra=1; end join_none   // backpressure
    rdburst(32'h80000040, 7, 9);
    for (int i=0;i<8;i++) begin
      logic [63:0] e; e = (i==1) ? 64'h10AB : 64'h1000+i;
      if (q[i]!==e) begin $display("FAIL rd[%0d]=%h exp %h",i,q[i],e); errs++; end
    end
    if (errs) $display("FAIL errs=%0d", errs); else $display("PASS"); $finish;
  end
  initial begin #100000 $display("FAIL timeout"); $finish; end
endmodule
