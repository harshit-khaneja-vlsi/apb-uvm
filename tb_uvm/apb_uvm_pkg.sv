// APB UVM environment (QuestaSim/VCS/Xcelium + UVM 1.2).
// Agent (sequencer/driver/monitor) -> predictor -> scoreboard.
// Sequences: directed read/write, back-to-back, error, constrained-random.
// Functional coverage: addr region x direction x error (6 reachable bins).
// NOTE: the 522/0 result in the README is from tb/tb_apb.v (Icarus), which
// mirrors this predictor/scoreboard model. This UVM env is written to run
// the same 22 directed + 500 random = 522 transactions on a UVM simulator.
`ifndef APB_UVM_PKG_SV
`define APB_UVM_PKG_SV
package apb_uvm_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  class apb_txn extends uvm_sequence_item;
    rand bit        write;
    rand bit [31:0] addr;
    rand bit [31:0] wdata;
    rand bit [3:0]  strb;
    bit [31:0] rdata;
    bit        slverr;
    constraint c_addr { addr dist {
        [32'h00:32'h1C] :/ 75, 32'h20 :/ 15, [32'h24:32'h40] :/ 10 };
        addr[1:0] == 2'b00; }
    constraint c_strb { strb dist {4'hF :/ 75, 4'b0011 :/ 25}; }
    `uvm_object_utils_begin(apb_txn)
      `uvm_field_int(write, UVM_ALL_ON) `uvm_field_int(addr, UVM_ALL_ON)
      `uvm_field_int(wdata, UVM_ALL_ON) `uvm_field_int(rdata, UVM_ALL_ON)
      `uvm_field_int(slverr, UVM_ALL_ON)
    `uvm_object_utils_end
    function new(string name="apb_txn"); super.new(name); endfunction
  endclass

  class apb_sequencer extends uvm_sequencer #(apb_txn);
    `uvm_component_utils(apb_sequencer)
    function new(string name, uvm_component parent); super.new(name,parent); endfunction
  endclass

  class apb_driver extends uvm_driver #(apb_txn);
    `uvm_component_utils(apb_driver)
    virtual apb_if vif;
    function new(string name, uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual apb_if)::get(this,"","vif",vif))
        `uvm_fatal("NOVIF","apb_if not set")
    endfunction
    task run_phase(uvm_phase phase);
      vif.psel<=0; vif.penable<=0;
      wait (vif.presetn === 1'b1);
      forever begin
        seq_item_port.get_next_item(req);
        @(posedge vif.pclk);
        vif.psel<=1; vif.penable<=0; vif.pwrite<=req.write;
        vif.paddr<=req.addr; vif.pwdata<=req.wdata; vif.pstrb<=req.strb;
        @(posedge vif.pclk); vif.penable<=1;
        do @(posedge vif.pclk); while (!vif.pready);
        req.rdata = vif.prdata; req.slverr = vif.pslverr;
        vif.psel<=0; vif.penable<=0;
        seq_item_port.item_done();
      end
    endtask
  endclass

  class apb_monitor extends uvm_monitor;
    `uvm_component_utils(apb_monitor)
    virtual apb_if vif;
    uvm_analysis_port #(apb_txn) ap;
    function new(string name, uvm_component parent);
      super.new(name,parent); ap = new("ap", this);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual apb_if)::get(this,"","vif",vif))
        `uvm_fatal("NOVIF","apb_if not set")
    endfunction
    task run_phase(uvm_phase phase);
      apb_txn t;
      forever begin
        @(posedge vif.pclk);
        if (vif.psel && vif.penable && vif.pready) begin
          t = apb_txn::type_id::create("t");
          t.write=vif.pwrite; t.addr=vif.paddr; t.wdata=vif.pwdata;
          t.strb=vif.pstrb; t.rdata=vif.prdata; t.slverr=vif.pslverr;
          ap.write(t);
        end
      end
    endtask
  endclass

  // Predictor: software copy of the register block. Given a monitored
  // transaction it works out what the DUT should have done (expected
  // PSLVERR / PRDATA) and updates its model on writes. Kept as its own
  // component so the scoreboard only does comparing + coverage.
  class apb_predictor extends uvm_component;
    `uvm_component_utils(apb_predictor)
    bit [31:0] model [8];
    function new(string name, uvm_component parent);
      super.new(name, parent);
      foreach (model[i]) model[i] = 0;
    endfunction
    function void predict(apb_txn t, output bit exp_err,
                          output bit [31:0] exp_rdata);
      exp_err = 0; exp_rdata = 0;
      if (t.addr < 32'h20 && t.addr[1:0] == 2'b00) begin
        if (t.write) begin
          if (t.strb[0]) model[t.addr[4:2]][7:0]   = t.wdata[7:0];
          if (t.strb[1]) model[t.addr[4:2]][15:8]  = t.wdata[15:8];
          if (t.strb[2]) model[t.addr[4:2]][23:16] = t.wdata[23:16];
          if (t.strb[3]) model[t.addr[4:2]][31:24] = t.wdata[31:24];
        end else exp_rdata = model[t.addr[4:2]];
      end else if (t.addr == 32'h20) begin
        exp_err = t.write; exp_rdata = 32'h4150_4231; // ID reg, read-only
      end else exp_err = 1; // unmapped / unaligned
    endfunction
  endclass

  class apb_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(apb_scoreboard)
    uvm_analysis_imp #(apb_txn, apb_scoreboard) imp;
    apb_predictor predictor;
    int unsigned checks, errors;
    // (guarded out on Verilator: no covergroup support there)
`ifndef VERILATOR
    covergroup cg_apb with function sample(apb_txn t);
      cp_region: coverpoint t.addr {
        bins rw = {[32'h00:32'h1C]}; bins id = {32'h20};
        bins unmapped = {[32'h24:32'h40]}; }
      cp_dir: coverpoint t.write { bins rd={0}; bins wr={1}; }
      cp_err: coverpoint t.slverr { bins ok={0}; bins err={1}; }
      cross cp_region, cp_dir, cp_err {
        ignore_bins rw_err =
          binsof(cp_region.rw) && binsof(cp_err.err);
        ignore_bins id_rd_err =
          binsof(cp_region.id) && binsof(cp_dir.rd) && binsof(cp_err.err);
        ignore_bins id_wr_ok =
          binsof(cp_region.id) && binsof(cp_dir.wr) && binsof(cp_err.ok);
        ignore_bins unmapped_ok =
          binsof(cp_region.unmapped) && binsof(cp_err.ok);
      }
    endgroup
`endif
    function new(string name, uvm_component parent);
      super.new(name,parent); imp=new("imp",this);
`ifndef VERILATOR
      cg_apb=new();
`endif
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      predictor = apb_predictor::type_id::create("predictor", this);
    endfunction
    function void write(apb_txn t);
      bit exp_err; bit [31:0] exp_rdata;
`ifndef VERILATOR
      cg_apb.sample(t);
`endif
      predictor.predict(t, exp_err, exp_rdata);
      checks++;
      if (t.slverr !== exp_err) begin errors++;
        `uvm_error("SB",$sformatf("err mismatch addr=%h",t.addr)) end
      if (!t.write && !exp_err && t.rdata !== exp_rdata) begin errors++;
        `uvm_error("SB",$sformatf("data mismatch addr=%h exp=%h got=%h",
                                  t.addr,exp_rdata,t.rdata)) end
    endfunction
    function void report_phase(uvm_phase phase);
`ifndef VERILATOR
      `uvm_info("SB",$sformatf("checks=%0d errors=%0d coverage=%.1f%%",
                checks,errors,cg_apb.get_coverage()),UVM_LOW)
`else
      `uvm_info("SB",$sformatf("checks=%0d errors=%0d",checks,errors),UVM_LOW)
`endif
    endfunction
  endclass

  class apb_agent extends uvm_agent;
    `uvm_component_utils(apb_agent)
    apb_sequencer sqr; apb_driver drv; apb_monitor mon;
    function new(string name, uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      sqr=apb_sequencer::type_id::create("sqr",this);
      drv=apb_driver::type_id::create("drv",this);
      mon=apb_monitor::type_id::create("mon",this);
    endfunction
    function void connect_phase(uvm_phase phase);
      drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction
  endclass

  class apb_env extends uvm_env;
    `uvm_component_utils(apb_env)
    apb_agent agent; apb_scoreboard sb;
    function new(string name, uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      agent=apb_agent::type_id::create("agent",this);
      sb=apb_scoreboard::type_id::create("sb",this);
    endfunction
    function void connect_phase(uvm_phase phase);
      agent.mon.ap.connect(sb.imp);
    endfunction
  endclass

  // Base sequence with a small helper so directed sequences stay readable.
  class apb_base_seq extends uvm_sequence #(apb_txn);
    function new(string name="apb_base_seq"); super.new(name); endfunction
    task do_xfer(bit wr, bit [31:0] addr, bit [31:0] wdata=0,
                 bit [3:0] strb=4'hF);
      req = apb_txn::type_id::create("req");
      start_item(req);
      req.write = wr; req.addr = addr; req.wdata = wdata; req.strb = strb;
      finish_item(req);
    endtask
  endclass

  // Directed: write all 8 registers, read them all back (16 transactions).
  class apb_directed_seq extends apb_base_seq;
    `uvm_object_utils(apb_directed_seq)
    function new(string name="apb_directed_seq"); super.new(name); endfunction
    task body();
      for (int i = 0; i < 8; i++) do_xfer(1, i*4, 32'h1000_0000 + i);
      for (int i = 0; i < 8; i++) do_xfer(0, i*4);
    endtask
  endclass

  // Back-to-back: strobe write immediately followed by readback of the
  // same register, no idle cycles inserted by the sequence (2 txns).
  // The driver starts the next setup phase right after PREADY.
  class apb_b2b_seq extends apb_base_seq;
    `uvm_object_utils(apb_b2b_seq)
    function new(string name="apb_b2b_seq"); super.new(name); endfunction
    task body();
      do_xfer(1, 32'h00, 32'hFFFF_FFFF, 4'b0101); // byte strobes
      do_xfer(0, 32'h00);
    endtask
  endclass

  // Error cases: ID read (ok), ID write (PSLVERR), unmapped read/write
  // (PSLVERR) - 4 transactions.
  class apb_error_seq extends apb_base_seq;
    `uvm_object_utils(apb_error_seq)
    function new(string name="apb_error_seq"); super.new(name); endfunction
    task body();
      do_xfer(0, 32'h20);              // ID register read
      do_xfer(1, 32'h20, 32'hDEAD);    // ID register write -> error
      do_xfer(0, 32'h40);              // unmapped read -> error
      do_xfer(1, 32'h24, 32'hDEAD);    // unmapped write -> error
    endtask
  endclass

  // Constrained-random: addr biased to mapped space by c_addr/c_strb.
  class apb_random_seq extends apb_base_seq;
    `uvm_object_utils(apb_random_seq)
    int unsigned n = 500;
    function new(string name="apb_random_seq"); super.new(name); endfunction
    task body();
      repeat (n) begin
        req = apb_txn::type_id::create("req");
        start_item(req);
        if (!req.randomize()) `uvm_error("SEQ","randomize failed")
        finish_item(req);
      end
    endtask
  endclass

  // Full test: 16 directed + 2 back-to-back + 4 error + 500 random
  // = 522 transactions, same plan as tb/tb_apb.v.
  class apb_test extends uvm_test;
    `uvm_component_utils(apb_test)
    apb_env env;
    function new(string name, uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      env=apb_env::type_id::create("env",this);
    endfunction
    task run_phase(uvm_phase phase);
      apb_directed_seq directed;
      apb_b2b_seq      b2b;
      apb_error_seq    err;
      apb_random_seq   random;
      phase.raise_objection(this);
      directed = apb_directed_seq::type_id::create("directed");
      b2b      = apb_b2b_seq::type_id::create("b2b");
      err      = apb_error_seq::type_id::create("err");
      random   = apb_random_seq::type_id::create("random");
      directed.start(env.agent.sqr);
      b2b.start(env.agent.sqr);
      err.start(env.agent.sqr);
      random.start(env.agent.sqr);
      phase.drop_objection(this);
    endtask
  endclass
endpackage
`endif
