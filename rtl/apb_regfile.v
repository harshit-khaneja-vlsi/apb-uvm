// Register file part: 8 x 32-bit registers + fixed ID register.
// pstrb decides which byte lanes get written.
`timescale 1ns/1ps
module apb_regfile (
    input  wire        pclk,
    input  wire        presetn,
    input  wire        wr_en,     // final write pulse from top
    input  wire        rd_en,     // final read pulse from top
    input  wire        is_rw,
    input  wire        is_id,
    input  wire [2:0]  reg_addr,  // paddr[4:2]
    input  wire [31:0] pwdata,
    input  wire [3:0]  pstrb,
    output wire [31:0] prdata
);
    reg [31:0] regs [0:7];
    integer i;

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            for (i = 0; i < 8; i = i + 1) regs[i] <= 0;
        end else begin
            if (wr_en) begin
                if (pstrb[0]) regs[reg_addr][7:0]   <= pwdata[7:0];
                if (pstrb[1]) regs[reg_addr][15:8]  <= pwdata[15:8];
                if (pstrb[2]) regs[reg_addr][23:16] <= pwdata[23:16];
                if (pstrb[3]) regs[reg_addr][31:24] <= pwdata[31:24];
            end
        end
    end

    // PRDATA is a combinational read mux, valid during the access phase.
    assign prdata = is_id ? 32'h4150_4231 :      // "APB1"
                    is_rw ? regs[reg_addr] : 32'h0;
endmodule
