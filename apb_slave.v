// APB3 slave register block: 8 x 32-bit RW regs at 0x00..0x1C,
// ID reg (RO) at 0x20 = 0x4150_4231 ("APB1"), PSLVERR on unmapped / RO write.
// PREADY wait-state parameter (0 = zero wait).
`timescale 1ns/1ps
module apb_slave #(
    parameter WAIT_STATES = 1
)(
    input  wire        pclk,
    input  wire        presetn,
    input  wire [31:0] paddr,
    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [31:0] pwdata,
    input  wire [3:0]  pstrb,
    output reg  [31:0] prdata,
    output wire        pready,
    output reg         pslverr
);
    reg [31:0] regs [0:7];
    reg [3:0] wait_cnt;
    wire access = psel & penable;
    assign pready = access & (wait_cnt >= WAIT_STATES);
    wire mapped = (paddr[31:6] == 0) & (paddr[1:0] == 0);
    wire is_id  = (paddr == 32'h20);
    wire is_rw  = mapped & (paddr[5:2] < 8);
    integer i;

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            wait_cnt <= 0; pslverr <= 0; prdata <= 0;
            for (i=0;i<8;i=i+1) regs[i] <= 0;
        end else begin
            if (access && !pready) wait_cnt <= wait_cnt + 1;
            else wait_cnt <= 0;
            pslverr <= 0;
            if (access && pready) begin
                if (!mapped || (!is_rw && !is_id) || (is_id && pwrite))
                    pslverr <= 1;
                if (pwrite && is_rw) begin
                    if (pstrb[0]) regs[paddr[4:2]][7:0]   <= pwdata[7:0];
                    if (pstrb[1]) regs[paddr[4:2]][15:8]  <= pwdata[15:8];
                    if (pstrb[2]) regs[paddr[4:2]][23:16] <= pwdata[23:16];
                    if (pstrb[3]) regs[paddr[4:2]][31:24] <= pwdata[31:24];
                end
                if (!pwrite)
                    prdata <= is_id ? 32'h4150_4231 :
                              is_rw ? regs[paddr[4:2]] : 32'h0;
            end
        end
    end
endmodule
