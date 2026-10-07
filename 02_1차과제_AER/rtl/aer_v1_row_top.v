// V1-row-F0 protocol baseline.
//
// This top uses the same round-robin row batcher as aer_v2_top, then sends the
// accepted row mask as ordinary flat addresses. It is FIFO-depth-0 and exists
// to isolate the channel-format difference between flat V1 and framed V2.

module aer_v1_row_top #(
    parameter integer N_ROWS = 16,
    parameter integer N_COLS = 16,
    parameter integer ROW_W  = $clog2(N_ROWS),
    parameter integer COL_W  = $clog2(N_COLS),
    parameter integer ADDR_W = ROW_W + COL_W,
    parameter integer N_REQ  = N_ROWS * N_COLS
) (
    input  wire                     clk,
    input  wire                     rst,

    input  wire [N_REQ-1:0]         req,
    output wire [N_REQ-1:0]         req_ack,

    output wire                     aer_valid,
    input  wire                     aer_ready,
    output wire [ADDR_W-1:0]        aer_addr
);

    wire                    batch_valid;
    wire                    batch_ready;
    wire [ROW_W-1:0]        batch_row;
    wire [N_COLS-1:0]       batch_col_mask;

    aer_row_batcher #(
        .N_ROWS (N_ROWS),
        .N_COLS (N_COLS),
        .ROW_W  (ROW_W),
        .COL_W  (COL_W),
        .N_REQ  (N_REQ)
    ) u_row_batcher (
        .clk            (clk),
        .rst            (rst),
        .req            (req),
        .req_ack        (req_ack),
        .batch_valid    (batch_valid),
        .batch_ready    (batch_ready),
        .batch_row      (batch_row),
        .batch_col_mask (batch_col_mask)
    );

    aer_flat_burst_tx #(
        .N_ROWS (N_ROWS),
        .N_COLS (N_COLS),
        .ROW_W  (ROW_W),
        .COL_W  (COL_W),
        .ADDR_W (ADDR_W)
    ) u_flat_burst_tx (
        .clk         (clk),
        .rst         (rst),
        .in_valid    (batch_valid),
        .in_ready    (batch_ready),
        .in_row      (batch_row),
        .in_col_mask (batch_col_mask),
        .out_valid   (aer_valid),
        .out_ready   (aer_ready),
        .out_addr    (aer_addr)
    );

endmodule
