// Integrated V2-F0 AER transmitter.
//
// This top shares aer_row_batcher's round-robin row scheduling and multi-hot
// request-acceptance contract with aer_v1_row_top, then uses aer_frame_tx to
// emit ROW_HEAD followed by ascending COL/COL_LAST words. It intentionally
// contains no event FIFO; reset abandons both a pending batch and any partial
// frame. The external ports are the original V2 integration contract.

module aer_v2_top #(
    parameter integer N_ROWS = 16,
    parameter integer N_COLS = 16,
    parameter integer ROW_W  = $clog2(N_ROWS),
    parameter integer COL_W  = $clog2(N_COLS),
    parameter integer DATA_W = (ROW_W > COL_W) ? ROW_W : COL_W,
    parameter integer N_REQ  = N_ROWS * N_COLS
) (
    input  wire                     clk,
    input  wire                     rst,

    input  wire [N_REQ-1:0]         req,
    output wire [N_REQ-1:0]         req_ack,

    output wire                     aer_valid,
    input  wire                     aer_ready,
    output wire [1:0]               aer_tag,
    output wire [DATA_W-1:0]        aer_data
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

    aer_frame_tx #(
        .N_ROWS (N_ROWS),
        .N_COLS (N_COLS),
        .ROW_W  (ROW_W),
        .COL_W  (COL_W),
        .DATA_W (DATA_W)
    ) u_frame_tx (
        .clk         (clk),
        .rst         (rst),
        .in_valid    (batch_valid),
        .in_ready    (batch_ready),
        .in_row      (batch_row),
        .in_col_mask (batch_col_mask),
        .out_valid   (aer_valid),
        .out_ready   (aer_ready),
        .out_tag     (aer_tag),
        .out_data    (aer_data)
    );

endmodule
