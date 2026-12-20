`timescale 1ns/1ps
interface apb_if(input logic pclk);
  logic presetn, psel, penable, pwrite, pready, pslverr;
  logic [31:0] paddr, pwdata, prdata;
  logic [3:0] pstrb;
endinterface

module tb_top;
  import uvm_pkg::*;
  import apb_uvm_pkg::*;
  logic pclk = 0;
  always #5 pclk = ~pclk;
  apb_if vif(pclk);
  apb_slave #(.WAIT_STATES(1)) dut (
    .pclk(pclk), .presetn(vif.presetn), .paddr(vif.paddr), .psel(vif.psel),
    .penable(vif.penable), .pwrite(vif.pwrite), .pwdata(vif.pwdata),
    .pstrb(vif.pstrb), .prdata(vif.prdata), .pready(vif.pready),
    .pslverr(vif.pslverr));
  initial begin
    vif.presetn = 0;
    #23 vif.presetn = 1;
  end
  initial begin
    uvm_config_db#(virtual apb_if)::set(null, "*", "vif", vif);
    run_test("apb_test");
  end
  initial begin
    #5000000;
    $display("TIMEOUT");
    $finish;
  end
endmodule
