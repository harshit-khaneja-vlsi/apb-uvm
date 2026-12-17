// APB control part: wait states (PREADY) and error flag (PSLVERR).
// Transfer completes in access phase when pready is high.
`timescale 1ns/1ps
module apb_ctrl #(
    parameter WAIT_STATES = 1
)(
    input  wire pclk,
    input  wire presetn,
    input  wire psel,
    input  wire penable,
    input  wire decode_err,
    output wire pready,
    output wire xfer_done,   // access phase finishing this cycle
    output reg  pslverr
);
    reg [3:0] wait_cnt;
    wire access = psel & penable;
    assign pready    = access & (wait_cnt >= WAIT_STATES);
    assign xfer_done = access & pready;

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            wait_cnt <= 0; pslverr <= 0;
        end else begin
            if (access && !pready) wait_cnt <= wait_cnt + 1;
            else                   wait_cnt <= 0;
            pslverr <= xfer_done && decode_err;
        end
    end
endmodule
