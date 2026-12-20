// Self-checking APB TB (Icarus-runnable mirror of the UVM env's
// scoreboard/predictor): reference reg model, random + directed,
// coverage bins addr-region x {read,write} x {ok,err}.
`timescale 1ns/1ps
module tb_apb;
    reg pclk=0, presetn=0, psel=0, penable=0, pwrite=0;
    reg [31:0] paddr=0, pwdata=0;
    reg [3:0] pstrb=4'hF;
    wire [31:0] prdata; wire pready, pslverr;
    apb_slave #(.WAIT_STATES(1)) dut (.pclk(pclk), .presetn(presetn),
        .paddr(paddr), .psel(psel), .penable(penable), .pwrite(pwrite),
        .pwdata(pwdata), .pstrb(pstrb), .prdata(prdata),
        .pready(pready), .pslverr(pslverr));
    always #5 pclk = ~pclk;

    reg [31:0] model [0:7];
    integer errors=0, checks=0, txns=0, seed=32'hBEEF;
    integer cov [0:11]; // region(0=rw,1=id,2=unmapped) x rw x err flattened
    integer i, region, idx;

    task apb_xfer(input wr, input [31:0] addr, input [31:0] wdata,
                  input [3:0] strb);
        reg exp_err; reg [31:0] exp_rdata;
        begin
            @(negedge pclk); psel=1; penable=0; pwrite=wr; paddr=addr;
            pwdata=wdata; pstrb=strb;
            @(negedge pclk); penable=1;
            // Sample PRDATA/PSLVERR in the final access cycle (PREADY
            // high), before the completing posedge.
            @(negedge pclk);
            while (!pready) @(negedge pclk);
            // predictor
            exp_err = 0; exp_rdata = 0;
            if (addr < 32'h20 && addr[1:0]==0) begin
                region = 0;
                if (wr) begin
                    if (strb[0]) model[addr[4:2]][7:0]=wdata[7:0];
                    if (strb[1]) model[addr[4:2]][15:8]=wdata[15:8];
                    if (strb[2]) model[addr[4:2]][23:16]=wdata[23:16];
                    if (strb[3]) model[addr[4:2]][31:24]=wdata[31:24];
                end else exp_rdata = model[addr[4:2]];
            end else if (addr == 32'h20) begin
                region = 1;
                if (wr) exp_err = 1; else exp_rdata = 32'h4150_4231;
            end else begin
                region = 2; exp_err = 1;
            end
            checks = checks + 1; txns = txns + 1;
            if (pslverr !== exp_err) begin
                errors=errors+1;
                $display("ERR MISMATCH addr=%h wr=%0d exp_err=%0d got=%0d",addr,wr,exp_err,pslverr);
            end
            if (!wr && !exp_err && prdata !== exp_rdata) begin
                errors=errors+1;
                $display("DATA MISMATCH addr=%h exp=%h got=%h",addr,exp_rdata,prdata);
            end
            idx = region*4 + (wr?2:0) + (exp_err?1:0);
            cov[idx] = cov[idx] + 1;
            @(negedge pclk); psel=0; penable=0; pwrite=0;
        end
    endtask

    integer cov_hit, r, a;
    reg [31:0] addr_sel;
    initial begin
        $dumpfile("apb.vcd"); $dumpvars(0, tb_apb);
        for (i=0;i<8;i=i+1) model[i]=0;
        for (i=0;i<12;i=i+1) cov[i]=0;
        #23 presetn=1;
        // Directed: all regs write/readback, ID read, ID write err, unmapped
        for (i=0;i<8;i=i+1) apb_xfer(1, i*4, 32'h1000_0000+i, 4'hF);
        for (i=0;i<8;i=i+1) apb_xfer(0, i*4, 0, 4'hF);
        apb_xfer(0, 32'h20, 0, 4'hF);
        apb_xfer(1, 32'h20, 32'hDEAD, 4'hF);
        apb_xfer(0, 32'h40, 0, 4'hF);
        apb_xfer(1, 32'h24, 32'hDEAD, 4'hF);
        apb_xfer(1, 32'h00, 32'hFFFF_FFFF, 4'b0101); // byte strobes
        apb_xfer(0, 32'h00, 0, 4'hF);
        // Constrained-random: 500 txns, addr biased to mapped space
        for (i=0;i<500;i=i+1) begin
            r = $random(seed) % 100; if (r<0) r=-r;
            a = $random(seed) % 12;  if (a<0) a=-a;
            addr_sel = (r<75) ? (a%8)*4 : (r<90) ? 32'h20 : 32'h24+(a%8)*4;
            apb_xfer(($random(seed)%2)!=0, addr_sel, $random(seed),
                     ($random(seed)%4==0) ? 4'b0011 : 4'hF);
        end
        cov_hit=0;
        // Reachable bins: rw-ok-r, rw-ok-w, id-ok-r, id-err-w, unmap-err-r, unmap-err-w = 6
        if (cov[0]>0) cov_hit=cov_hit+1;
        if (cov[2]>0) cov_hit=cov_hit+1;
        if (cov[4]>0) cov_hit=cov_hit+1;
        if (cov[7]>0) cov_hit=cov_hit+1;
        if (cov[9]>0) cov_hit=cov_hit+1;
        if (cov[11]>0) cov_hit=cov_hit+1;
        $display("RESULT txns=%0d checks=%0d errors=%0d", txns, checks, errors);
        $display("COVERAGE reachable_bins_hit=%0d/6 pct=%0d", cov_hit, cov_hit*100/6);
        if (errors==0) $display("TEST PASSED"); else $display("TEST FAILED");
        $finish;
    end
    initial begin #5000000; $display("TIMEOUT"); $finish; end
endmodule
