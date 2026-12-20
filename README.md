# APB Slave + UVM Testbench

APB slave with 8 registers, and a UVM environment to verify it.
This was my main UVM practice project.

## DUT division

| File | What it does |
|---|---|
| `rtl/apb_slave.v` | top module, only connections |
| `rtl/apb_decode.v` | address decode, decides valid / ID / error |
| `rtl/apb_ctrl.v` | wait states, PREADY and PSLVERR |
| `rtl/apb_regfile.v` | 8 x 32-bit registers + ID register |

```
 paddr --> apb_decode --is_rw/is_id/err--+
 psel/penable --> apb_ctrl --pready------+--> apb_regfile --> prdata
 pwdata/pstrb ---------------------------+
```

Register map: `0x00` to `0x1C` normal RW registers (byte strobes
supported), `0x20` ID register = `0x4150_4231`, read only. Wrong
address or writing ID register gives PSLVERR. Wait states are a
parameter, default 1.

## Verification

- `tb_uvm/` - UVM env: agent (sequencer, driver, monitor),
  predictor (separate component, software copy of the registers),
  scoreboard (compares + covergroup). Sequences: directed
  read/write (16), back-to-back strobe write + readback (2),
  error cases - ID write / unmapped read / unmapped write (4),
  and constrained-random (500). Total 522, same plan as the
  plain TB below. Needs Questa/VCS/Xcelium type simulator,
  `make uvm` prints the command.
  Honest note: I have not run this UVM part on Questa yet, so
  the result below is NOT from the UVM env.
- `tb/tb_apb.v` - same checking idea (same predictor model,
  same 22 directed + 500 random plan) in plain Verilog so it
  runs on Icarus. This is the one giving results below.

## Things I learnt

- APB has setup phase then access phase, transfer finishes only
  when PREADY is high in access phase.
- Predictor is just a software copy of registers, kept separate
  from the scoreboard so scoreboard only compares.
  Whatever DUT should do, predictor does first and then compare.

## Run

    make sim    # plain Verilog TB on Icarus (gives result below)
    make uvm    # prints Questa command for the UVM env

## Result (from sim.log)

| Metric | Value |
|---|---|
| Transactions checked | 522 (22 directed + 500 random) |
| Errors | 0 |
| Coverage bins hit | 6/6 reachable bins |
