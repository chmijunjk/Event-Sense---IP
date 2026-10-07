// V1-F4: flat round-robin AER plus a parameterized address FIFO.
//
// The arbiter's one-entry holding register is retained in front of the FIFO.
// With FIFO_DEPTH=4 the implementation can therefore hold four queued FIFO
// entries plus one event in the arbiter output stage during backpressure.

module aer_v1_fifo_top #(
    parameter integer N_ROWS      = 16,
    parameter integer N_COLS      = 16,
    parameter integer ROW_W       = $clog2(N_ROWS),
    parameter integer COL_W       = $clog2(N_COLS),
    parameter integer N_REQ       = N_ROWS * N_COLS,
    parameter integer ADDR_W      = ROW_W + COL_W,
    parameter integer FIFO_DEPTH  = 4
) (
    input  wire                       clk,
    input  wire                       rst,
    input  wire [N_REQ-1:0]           req,
    output wire [N_REQ-1:0]           req_ack,
    output wire                       aer_valid,
    input  wire                       aer_ready,
    output wire [ADDR_W-1:0]          aer_addr,
    output wire [$clog2(FIFO_DEPTH+1)-1:0] fifo_level
);

    // The flattened address contract is intentionally limited to square,
    // power-of-two arrays, matching aer_flat_core's supported configurations.
    generate
        if ((FIFO_DEPTH < 1) || (N_ROWS < 2) || (N_COLS < 2) ||
            (N_ROWS != N_COLS) || ((N_ROWS & (N_ROWS - 1)) != 0) ||
            ((N_COLS & (N_COLS - 1)) != 0) ||
            (ROW_W != $clog2(N_ROWS)) || (COL_W != $clog2(N_COLS)) ||
            (N_REQ != (N_ROWS * N_COLS)) || (ADDR_W != (ROW_W + COL_W))) begin : gen_invalid_configuration
            AER_V1_FIFO_REQUIRES_POWER_OF_TWO_SQUARE_ARRAY invalid_parameters();
        end
    endgenerate

    wire                 arb_valid;
    wire                 arb_ready;
    wire [ADDR_W-1:0]    arb_addr;

    aer_flat_core #(
        .N_ROWS     (N_ROWS),
        .N_COLS     (N_COLS),
        .ROW_W      (ROW_W),
        .COL_W      (COL_W),
        .N_REQ      (N_REQ),
        .ADDR_W     (ADDR_W),
        .ARB_POLICY (1)
    ) u_round_robin (
        .clk       (clk),
        .rst       (rst),
        .req       (req),
        .req_ack   (req_ack),
        .aer_valid (arb_valid),
        .aer_ready (arb_ready),
        .aer_addr  (arb_addr)
    );

    aer_event_fifo #(
        .WIDTH (ADDR_W),
        .DEPTH (FIFO_DEPTH)
    ) u_event_fifo (
        .clk       (clk),
        .rst       (rst),
        .in_valid  (arb_valid),
        .in_ready  (arb_ready),
        .in_data   (arb_addr),
        .out_valid (aer_valid),
        .out_ready (aer_ready),
        .out_data  (aer_addr),
        .level     (fifo_level)
    );

endmodule
