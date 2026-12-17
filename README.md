# APB Slave + UVM Testbench

APB slave with 8 registers, and a UVM environment to verify it. This was my main UVM practice project.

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

Registers are at 0x00 to 0x1C, ID register at 0x20 (read only, value 0x41504231). Writing ID or a wrong address gives PSLVERR. PSTRB byte enables are supported. There is a WAIT_STATES parameter for PREADY delay.

## UVM side

All UVM classes are in one package file, `tb_uvm/apb_uvm_pkg.sv`, so I can read it top to bottom: sequence item, sequences, driver, monitor, scoreboard, coverage, agent, env, test. Scoreboard keeps a copy of the registers and checks every read, also checks PSLVERR and the ID value. Coverage covers read/write, address ranges, strobe patterns and error cases.

## Run

```
make sim
```

This runs the directed + random testbench `tb/tb_apb.v` with Icarus Verilog. The UVM package needs a simulator with UVM support to run.

## Result

- Transactions checked: 522
- Errors: 0
- Coverage bins hit: 6/6
