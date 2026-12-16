# ---------------------------------------------------------------------------
# build_soc.tcl -- Nios V/m test system for the AES-128 accelerator (DE10-Standard)
#
# Generates soc_sys: PLL (50 -> 35 MHz) + Nios V/m + 64 KB on-chip RAM +
# JTAG UART + LED PIO + an exported Avalon-MM bridge that top.sv connects to
# aes_avalon.sv. The system clock is exported (sys_clk) so aes_avalon runs on it.
# Same structure as the hardware-security course projects (DE1-SoC), retargeted
# to the DE10-Standard (Cyclone V 5CSXFC6D6F31C6).
#
# Usage:  qsys-script --script=build_soc.tcl   (Quartus environment loaded)
# ---------------------------------------------------------------------------
package require -exact qsys 25.1

create_system soc_sys
set_project_property DEVICE_FAMILY {Cyclone V}
set_project_property DEVICE {5CSXFC6D6F31C6}

# ---- Instances ----
add_instance clk_in clock_source
add_instance pll    altera_pll
add_instance sysbr  altera_clock_bridge
add_instance cpu    intel_niosv_m
add_instance ram    altera_avalon_onchip_memory2
add_instance juart  altera_avalon_jtag_uart
add_instance bridge altera_avalon_mm_bridge
add_instance led    altera_avalon_pio

# ---- 50 MHz board clock (CLOCK_50) -> PLL -> 35 MHz system clock ----
# 35 MHz because the AES key schedule does not close timing at 50 MHz
# (Fmax ~36.9 MHz, see README.md).
set_instance_parameter_value clk_in clockFrequency 50000000
set_instance_parameter_value pll gui_reference_clock_frequency 50.0
set_instance_parameter_value pll gui_operation_mode {normal}
set_instance_parameter_value pll gui_number_of_clocks 1
set_instance_parameter_value pll gui_output_clock_frequency0 35.0
# A clock cannot be connected internally and exported at the same time:
# export the output of a clock bridge fed by the PLL.
set_instance_parameter_value sysbr EXPLICIT_CLOCK_RATE 35000000

# ---- 64 KB on-chip RAM, initialized from ram.hex ----
set_instance_parameter_value ram memorySize 65536
set_instance_parameter_value ram initMemContent 1
set_instance_parameter_value ram useNonDefaultInitFile 1
set_instance_parameter_value ram initializationFileName {ram.hex}
set_instance_parameter_value ram writable 1
set_instance_parameter_value ram dualPort 0

# ---- Nios V/m boots from RAM. No debug module: not needed for this test ----
set_instance_parameter_value cpu resetSlave {ram.s1}
set_instance_parameter_value cpu resetOffset 0
set_instance_parameter_value cpu enableDebug 0

# ---- 10 red LEDs (LEDR[9:0]) ----
set_instance_parameter_value led width 10
set_instance_parameter_value led direction {Output}
set_instance_parameter_value led generateIRQ 0

# ---- Avalon-MM bridge: CPU agent, host exported to top (256 B window) ----
set_instance_parameter_value bridge DATA_WIDTH 32
set_instance_parameter_value bridge ADDRESS_WIDTH 8
set_instance_parameter_value bridge ADDRESS_UNITS {SYMBOLS}

# ============================ Connections ==================================
add_connection clk_in.clk       pll.refclk
add_connection clk_in.clk_reset pll.reset
add_connection pll.outclk0      sysbr.in_clk
add_connection pll.outclk0      ram.clk1
add_connection clk_in.clk_reset ram.reset1
foreach {blk} {cpu juart bridge led} {
    add_connection pll.outclk0      ${blk}.clk
    add_connection clk_in.clk_reset ${blk}.reset
}

add_connection cpu.data_manager        ram.s1
add_connection cpu.instruction_manager ram.s1
add_connection cpu.data_manager        juart.avalon_jtag_slave
add_connection cpu.data_manager        bridge.s0
add_connection cpu.data_manager        led.s1
add_connection cpu.data_manager        cpu.timer_sw_agent

# ---- Address map (as seen by the CPU) ----
set_connection_parameter_value cpu.instruction_manager/ram.s1           baseAddress 0x00000000
set_connection_parameter_value cpu.data_manager/ram.s1                  baseAddress 0x00000000
set_connection_parameter_value cpu.data_manager/bridge.s0               baseAddress 0x10000000
set_connection_parameter_value cpu.data_manager/juart.avalon_jtag_slave baseAddress 0x10020040
set_connection_parameter_value cpu.data_manager/cpu.timer_sw_agent      baseAddress 0x10020080
set_connection_parameter_value cpu.data_manager/led.s1                  baseAddress 0x10020100

add_connection cpu.platform_irq_rx juart.irq
set_connection_parameter_value cpu.platform_irq_rx/juart.irq irqNumber 2

# ============================ Exports ======================================
add_interface          clk    clock sink
set_interface_property clk    EXPORT_OF clk_in.clk_in
add_interface          reset  reset sink
set_interface_property reset  EXPORT_OF clk_in.clk_in_reset
add_interface          sys_clk    clock source
set_interface_property sys_clk    EXPORT_OF sysbr.out_clk
add_interface          pll_locked conduit end
set_interface_property pll_locked EXPORT_OF pll.locked
add_interface          led    conduit end
set_interface_property led    EXPORT_OF led.external_connection
add_interface          periph avalon master
set_interface_property periph EXPORT_OF bridge.m0

save_system soc_sys.qsys
