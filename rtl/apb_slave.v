// APB slave top module. Connects decode + control + regfile.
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
    output wire [31:0] prdata,
    output wire        pready,
    output wire        pslverr
);
    wire is_rw, is_id, decode_err, xfer_done;

    apb_decode u_decode (
        .paddr(paddr), .pwrite(pwrite),
        .is_rw(is_rw), .is_id(is_id), .decode_err(decode_err));

    apb_ctrl #(.WAIT_STATES(WAIT_STATES)) u_ctrl (
        .pclk(pclk), .presetn(presetn), .psel(psel), .penable(penable),
        .decode_err(decode_err), .pready(pready),
        .xfer_done(xfer_done), .pslverr(pslverr));

    apb_regfile u_regfile (
        .pclk(pclk), .presetn(presetn),
        .wr_en(xfer_done && pwrite && is_rw),
        .rd_en(xfer_done && !pwrite),
        .is_rw(is_rw), .is_id(is_id), .reg_addr(paddr[4:2]),
        .pwdata(pwdata), .pstrb(pstrb), .prdata(prdata));
endmodule
