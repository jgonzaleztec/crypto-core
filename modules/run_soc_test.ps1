# run_soc_test.ps1

$AES_SRC = Get-ChildItem -Path "aes_128\verilog\src\*.sv" | Select-Object -ExpandProperty FullName
$RISCV_DIR = "RISC-V-Processor\Processor"
# The RISC-V files all `include` each other from the Processor directory, so we should set that as an include dir
# PROCESSOR.v is the top file for the RISC-V. Wait, IFU and INST_MEM might need to be resolved.
# Let's just point to PROCESSOR.v and include the folders.

iverilog -g2012 -I "$RISCV_DIR" -I "RISC-V-Processor\Instruction Fetch Unit" -I "RISC-V-Processor\Register file" -I "RISC-V-Processor\ALU" -I "RISC-V-Processor\Datapath" -I "RISC-V-Processor\Control Unit" -o soc_sim.vvp $AES_SRC "$RISCV_DIR\PROCESSOR.v" "soc_top.sv" "tb_soc.sv"

if ($LASTEXITCODE -eq 0) {
    Write-Host "Compilation Successful! Running Simulation..."
    vvp soc_sim.vvp
} else {
    Write-Host "Compilation Failed."
}
