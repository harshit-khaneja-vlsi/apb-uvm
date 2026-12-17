# APB Slave + UVM Environment
APB3 slave register block with a full UVM verification environment.

## DUT (`rtl/apb_slave.v`)
- 8 x 32-bit RW registers (0x00-0x1C), byte strobes (PSTRB)
- Read-only ID register at 0x20 = 0x4150_4231
- PSLVERR on unmapped access and write-to-RO; parameterised PREADY
  wait states

## UVM environment (`tb_uvm/`)
Agent (sequencer/driver/monitor), scoreboard with register predictor,
constrained-random sequence (address-region weighted), covergroup
crossing address region x direction x error with unreachable bins
ignored. Run with QuestaSim/VCS/Xcelium + UVM 1.2 (`make uvm` prints
the command).

## Runnable regression (`tb/tb_apb.v`)
Icarus-runnable self-checking TB mirroring the UVM scoreboard/
predictor and coverage model, so the design is verifiable without a
commercial simulator licence.

## Run
    make sim        # Icarus Verilog regression

## Measured results (Icarus Verilog 12.0, see sim.log)
| Metric | Value |
|---|---|
| Transactions checked (22 directed + 500 random) | 522 |
| Errors | 0 |
| Reachable coverage bins (region x R/W x ok/err) | 6/6 (100%) |
