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
    output wire pslverr
);
    reg [3:0] wait_cnt;
    wire access = psel & penable;
    assign pready    = access & (wait_cnt >= WAIT_STATES);
    assign xfer_done = access & pready;
    // PSLVERR is valid in the final access cycle, with PREADY.
    assign pslverr   = xfer_done & decode_err;

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            wait_cnt <= 0;
        end else begin
            if (access && !pready) wait_cnt <= wait_cnt + 1;
            else                   wait_cnt <= 0;
        end
    end
endmodule
