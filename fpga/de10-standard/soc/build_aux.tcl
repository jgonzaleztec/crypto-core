# ---------------------------------------------------------------------------
# build_aux.tcl -- Board-side helpers for the Rocket SoC (qsys-script)
#
# aux_sys: PLL (CLOCK_50 -> 35 MHz SoC clock) + a JTAG UART whose Avalon agent
# is exported to rtl/uart_jtag_bridge.sv, so the SoC's UART can be read with
# juart-terminal over the board's USB-Blaster (no USB-UART adapter needed).
# 35 MHz because the AES key schedule does not close timing at 50 MHz.
# ---------------------------------------------------------------------------
package require -exact qsys 25.1

create_system aux_sys
set_project_property DEVICE_FAMILY {Cyclone V}
set_project_property DEVICE {5CSXFC6D6F31C6}

add_instance clk_in clock_source
add_instance pll    altera_pll
add_instance sysbr  altera_clock_bridge
add_instance juart  altera_avalon_jtag_uart

set_instance_parameter_value clk_in clockFrequency 50000000
set_instance_parameter_value pll gui_reference_clock_frequency 50.0
set_instance_parameter_value pll gui_operation_mode {normal}
set_instance_parameter_value pll gui_number_of_clocks 1
set_instance_parameter_value pll gui_output_clock_frequency0 35.0
set_instance_parameter_value sysbr EXPLICIT_CLOCK_RATE 35000000
set_instance_parameter_value juart writeBufferDepth 1024
# Host -> SoC FIFO: the host fills it once per jtagd poll (~100 ms), so its
# depth bounds the download rate of the UART loader (64 B gave ~1 KB/s).
set_instance_parameter_value juart readBufferDepth 8192

add_connection clk_in.clk       pll.refclk
add_connection clk_in.clk_reset pll.reset
add_connection pll.outclk0      sysbr.in_clk
add_connection pll.outclk0      juart.clk
add_connection clk_in.clk_reset juart.reset

add_interface          clk        clock sink
set_interface_property clk        EXPORT_OF clk_in.clk_in
add_interface          reset      reset sink
set_interface_property reset      EXPORT_OF clk_in.clk_in_reset
add_interface          sys_clk    clock source
set_interface_property sys_clk    EXPORT_OF sysbr.out_clk
add_interface          pll_locked conduit end
set_interface_property pll_locked EXPORT_OF pll.locked
add_interface          juart      avalon slave
set_interface_property juart      EXPORT_OF juart.avalon_jtag_slave

save_system aux_sys.qsys
