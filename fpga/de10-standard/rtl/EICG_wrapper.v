// ---------------------------------------------------------------------------
// EICG_wrapper.v -- FPGA replacement for Chipyard's integrated clock gate
//
// The original (chipyard vsrc/EICG_wrapper.v) gates the clock with a latch,
// which an FPGA cannot do cleanly: it creates a derived clock on general
// routing. Here the clock passes through ungated. The only gate in
// CryptoSoCConfig is the tile's clock-gater (0x0010_0000), which reset leaves
// enabled and the firmware never touches.
// ---------------------------------------------------------------------------
module EICG_wrapper(
  output out,
  input  en,
  input  test_en,
  input  in
);
  assign out = in;
endmodule
