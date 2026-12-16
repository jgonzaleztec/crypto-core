# ---------------------------------------------------------------------------
# top.sdc -- timing constraints for the DE10-Standard AES test system
# soc_sys brings its own .sdc (Nios V, JTAG UART); this file covers the top.
# ---------------------------------------------------------------------------
create_clock -name CLOCK_50 -period 20.000 [get_ports CLOCK_50]
derive_pll_clocks
derive_clock_uncertainty

# Push button and LEDs are not timing-critical
set_false_path -from [get_ports {KEY[*]}]
set_false_path -to   [get_ports {LEDR[*]}]

# The power-on reset (CLOCK_50 domain) clears the sys_clk reset synchronizer
# asynchronously; the synchronizer handles the release, so the
# CLOCK_50 -> sys_clk recovery check on its clear input is not a real path.
set_false_path -from [get_registers {por_cnt[*]}] -to [get_registers {rst_sync_n[*]}]
