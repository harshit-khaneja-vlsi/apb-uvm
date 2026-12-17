// Address decode for APB slave.
// 0x00 to 0x1C : 8 normal RW registers
// 0x20         : ID register, read only
// anything else: error
`timescale 1ns/1ps
module apb_decode (
    input  wire [31:0] paddr,
    input  wire        pwrite,
    output wire        is_rw,
    output wire        is_id,
    output wire        decode_err
);
    wire mapped = (paddr[31:6] == 0) & (paddr[1:0] == 0); // aligned, in range
    assign is_id  = (paddr == 32'h20);
    assign is_rw  = mapped & (paddr[5:2] < 8);
    assign decode_err = !mapped || (!is_rw && !is_id) || (is_id && pwrite);
endmodule
