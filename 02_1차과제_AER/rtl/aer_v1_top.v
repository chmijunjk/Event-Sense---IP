// V1-F0 comparison wrapper: round-robin arbitration only, FIFO depth zero.
// This is deliberately not the full queued V1 architecture from the design
// plan. It isolates arbitration policy while retaining the exact same
// one-entry valid/ready output holding stage as V0.

module aer_v1_top #(
    parameter integer N_ROWS = 16,
    parameter integer N_COLS = 16,
    parameter integer ROW_W  = $clog2(N_ROWS),
    parameter integer COL_W  = $clog2(N_COLS),
    parameter integer N_REQ  = N_ROWS * N_COLS,
    parameter integer ADDR_W = ROW_W + COL_W
) (
    input  wire                  clk,
    input  wire                  rst,
    input  wire [N_REQ-1:0]      req,
    output wire [N_REQ-1:0]      req_ack,
    output wire                  aer_valid,
    input  wire                  aer_ready,
    output wire [ADDR_W-1:0]     aer_addr
);

    aer_flat_core #(
        .N_ROWS     (N_ROWS),
        .N_COLS     (N_COLS),
        .ROW_W      (ROW_W),
        .COL_W      (COL_W),
        .N_REQ      (N_REQ),
        .ADDR_W     (ADDR_W),
        .ARB_POLICY (1)
    ) u_flat_core (
        .clk       (clk),
        .rst       (rst),
        .req       (req),
        .req_ack   (req_ack),
        .aer_valid (aer_valid),
        .aer_ready (aer_ready),
        .aer_addr  (aer_addr)
    );

endmodule
