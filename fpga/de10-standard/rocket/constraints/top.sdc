# ---------------------------------------------------------------------------
# top.sdc -- timing constraints for the Rocket SoC on the DE10-Standard
# aux_sys brings its own .sdc (JTAG UART). The SoC runs on the PLL output.
# ---------------------------------------------------------------------------
create_clock -name CLOCK_50 -period 20.000 [get_ports CLOCK_50]
derive_pll_clocks
derive_clock_uncertainty

set_false_path -from [get_ports {KEY[*] UART_RXD}]
set_false_path -to   [get_ports {LEDR[*] UART_TXD}]

# The power-on reset (CLOCK_50 domain) clears the sys_clk reset synchronizer
# asynchronously; the synchronizer itself handles the release, so the
# CLOCK_50 -> sys_clk recovery check on its clear input is not a real path.
set_false_path -from [get_registers {por_cnt[*]}] -to [get_registers {rst_sync[*]}]
