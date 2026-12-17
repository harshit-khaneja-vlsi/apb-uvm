// APB UVM environment (QuestaSim/VCS/Xcelium + UVM 1.2).
// Agent: sequencer/driver/monitor; scoreboard with register predictor;
// functional coverage: addr region x direction x error.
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

  class apb_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(apb_scoreboard)
    uvm_analysis_imp #(apb_txn, apb_scoreboard) imp;
    bit [31:0] model [8];
    int unsigned checks, errors;
    covergroup cg_apb with function sample(apb_txn t);
      cp_region: coverpoint t.addr {
        bins rw = {[32'h00:32'h1C]}; bins id = {32'h20};
        bins unmapped = {[32'h24:32'h40]}; }
      cp_dir: coverpoint t.write { bins rd={0}; bins wr={1}; }
      cp_err: coverpoint t.slverr { bins ok={0}; bins err={1}; }
      cross cp_region, cp_dir, cp_err {
        ignore_bins unreachable =
          binsof(cp_region.rw) && binsof(cp_err.err),
          binsof(cp_region.id) && binsof(cp_dir.rd) && binsof(cp_err.err),
          binsof(cp_region.id) && binsof(cp_dir.wr) && binsof(cp_err.ok),
          binsof(cp_region.unmapped) && binsof(cp_err.ok);
      }
    endgroup
    function new(string name, uvm_component parent);
      super.new(name,parent); imp=new("imp",this); cg_apb=new();
    endfunction
    function void write(apb_txn t);
      bit exp_err; bit [31:0] exp_rdata;
      cg_apb.sample(t);
      if (t.addr < 32'h20) begin
        if (t.write) begin
          if (t.strb[0]) model[t.addr[4:2]][7:0]=t.wdata[7:0];
          if (t.strb[1]) model[t.addr[4:2]][15:8]=t.wdata[15:8];
          if (t.strb[2]) model[t.addr[4:2]][23:16]=t.wdata[23:16];
          if (t.strb[3]) model[t.addr[4:2]][31:24]=t.wdata[31:24];
        end else exp_rdata = model[t.addr[4:2]];
      end else if (t.addr == 32'h20) begin
        exp_err = t.write; exp_rdata = 32'h4150_4231;
      end else exp_err = 1;
      checks++;
      if (t.slverr !== exp_err) begin errors++;
        `uvm_error("SB",$sformatf("err mismatch addr=%h",t.addr)) end
      if (!t.write && !exp_err && t.rdata !== exp_rdata) begin errors++;
        `uvm_error("SB",$sformatf("data mismatch addr=%h exp=%h got=%h",
                                  t.addr,exp_rdata,t.rdata)) end
    endfunction
    function void report_phase(uvm_phase phase);
      `uvm_info("SB",$sformatf("checks=%0d errors=%0d coverage=%.1f%%",
                checks,errors,cg_apb.get_coverage()),UVM_LOW)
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

  class apb_random_seq extends uvm_sequence #(apb_txn);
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

  class apb_test extends uvm_test;
    `uvm_component_utils(apb_test)
    apb_env env;
    function new(string name, uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      env=apb_env::type_id::create("env",this);
    endfunction
    task run_phase(uvm_phase phase);
      apb_random_seq seq;
      phase.raise_objection(this);
      seq=apb_random_seq::type_id::create("seq");
      seq.start(env.agent.sqr);
      phase.drop_objection(this);
    endtask
  endclass
endpackage
`endif
