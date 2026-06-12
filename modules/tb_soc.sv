`timescale 1ns / 1ps

module tb_soc;

    // Clock and Reset Signals
    logic clk;
    logic reset;

    // Instantiate the Top-Level SoC
    soc_top u_soc_top (
        .clk(clk),
        .reset(reset)
    );

    // Clock Generation (50 MHz)
    always #10 clk = ~clk;

    // Test Sequence
    initial begin
        $monitor("Time=%0t | PC=%x | instr=%x | Addr=%x We=%b Re=%b WData=%x RData=%x rst_n=%b AES_ACK=%b", 
                  $time, u_soc_top.u_processor.IFU_module.PC, u_soc_top.u_processor.instruction_code, 
                  u_soc_top.data_addr, u_soc_top.data_we, u_soc_top.data_re, u_soc_top.data_wdata, u_soc_top.data_rdata,
                  u_soc_top.rst_n, u_soc_top.u_aes_mmio.ack);

        // Initialize Signals
        clk = 0;
        reset = 1; // Processor expects active-high reset

        // Hold reset for a few cycles
        #50;
        
        // Release reset
        reset = 0;

        // The processor will now start executing instructions from INST_MEM.
        // Let it run for enough cycles to write the keys, trigger AES, wait, and read out.
        // It has 58 instructions. Let's give it plenty of time (e.g. 5000 ns).
        #2000;

        // Print final status for quick debugging
        $display("-------------------------------------------");
        $display("Simulation Finished.");
        $display("Final AES Output Registers from Memory-Mapped reads (in RISC-V CPU regs):");
        
        // Due to the way the original processor was structured, we can peak into the Register File
        // The processor's reg_file is instantiated inside the DATAPATH.
        // Path: u_soc_top.u_processor.datapath_module.reg_file_module.registers
        $display("x10 = %x", u_soc_top.u_processor.datapath_module.reg_file_module.reg_memory[10]);
        $display("x11 = %x", u_soc_top.u_processor.datapath_module.reg_file_module.reg_memory[11]);
        $display("x12 = %x", u_soc_top.u_processor.datapath_module.reg_file_module.reg_memory[12]);
        $display("x13 = %x", u_soc_top.u_processor.datapath_module.reg_file_module.reg_memory[13]);
        $display("-------------------------------------------");

        $finish;
    end

    // Dump waveforms to check what happened over time
    initial begin
        $dumpfile("soc_wave.vcd");
        $dumpvars(0, tb_soc);
    end

endmodule
