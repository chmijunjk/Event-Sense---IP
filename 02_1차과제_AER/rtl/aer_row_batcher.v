// Round-robin row batcher shared by the V1-row-F0 and V2-F0 transmitters.
//
// req[row*N_COLS + col] is a sticky source request. The source holds each bit
// through an edge on which the corresponding req_ack bit is asserted. A batch
// snapshots every pending column in one selected row and keeps its valid/row/
// mask outputs stable until the downstream serializer accepts it.
//
// req_ack is intentionally multi-hot: on batch_valid && batch_ready it marks
// exactly the stored columns accepted by that row batch. Deeper event queues,
// repeated events at one pixel, and coalescing remain source-side concerns.
//
// To preserve burst accumulation, a new batch is captured only while the
// downstream serializer reports ready. Requests continue accumulating while
// that serializer is busy. Reset abandons any held but unaccepted batch.

module aer_row_batcher #(
    parameter integer N_ROWS = 16,
    parameter integer N_COLS = 16,
    parameter integer ROW_W  = $clog2(N_ROWS),
    parameter integer COL_W  = $clog2(N_COLS),
    parameter integer N_REQ  = N_ROWS * N_COLS
) (
    input  wire                     clk,
    input  wire                     rst,

    input  wire [N_REQ-1:0]         req,
    output wire [N_REQ-1:0]         req_ack,

    output reg                      batch_valid,
    input  wire                     batch_ready,
    output reg  [ROW_W-1:0]         batch_row,
    output reg  [N_COLS-1:0]        batch_col_mask
);

    wire [N_ROWS-1:0] row_has_request;
    reg                 grant_valid;
    reg [ROW_W-1:0]     grant_row;
    reg [N_COLS-1:0]    grant_col_mask;
    reg [ROW_W-1:0]     row_rr_ptr;

    wire batch_accept;
    assign batch_accept = !rst && batch_valid && batch_ready;

    genvar row_index;
    generate
        for (row_index = 0;
             row_index < N_ROWS;
             row_index = row_index + 1) begin : gen_row_pending
            assign row_has_request[row_index] =
                |req[row_index*N_COLS +: N_COLS];
        end
    endgenerate

    // Static suffix scan followed by wrap avoids a dynamically rotated
    // request vector and maps cleanly in both Vivado and Genus.
    integer scan_row;
    always @* begin
        grant_valid = 1'b0;
        grant_row   = {ROW_W{1'b0}};

        for (scan_row = 0; scan_row < N_ROWS; scan_row = scan_row + 1) begin
            if (!grant_valid && (scan_row >= row_rr_ptr) &&
                row_has_request[scan_row]) begin
                grant_valid = 1'b1;
                grant_row   = scan_row;
            end
        end

        for (scan_row = 0; scan_row < N_ROWS; scan_row = scan_row + 1) begin
            if (!grant_valid && row_has_request[scan_row]) begin
                grant_valid = 1'b1;
                grant_row   = scan_row;
            end
        end
    end

    // Convert the selected row into the complete column mask that will be
    // registered as one stable downstream transaction.
    integer mask_row;
    always @* begin
        grant_col_mask = {N_COLS{1'b0}};
        for (mask_row = 0; mask_row < N_ROWS; mask_row = mask_row + 1) begin
            if (grant_valid && (grant_row == mask_row)) begin
                grant_col_mask = req[mask_row*N_COLS +: N_COLS];
            end
        end
    end

    // Decode the accepted stored row/mask back onto the flat acknowledge
    // vector. No live req bit gates the result: the source contract requires
    // the snapshotted requests to remain asserted through this edge.
    genvar ack_row;
    genvar ack_col;
    generate
        for (ack_row = 0; ack_row < N_ROWS; ack_row = ack_row + 1) begin : gen_ack_row
            localparam [ROW_W-1:0] ACK_ROW_VALUE = ack_row;
            for (ack_col = 0; ack_col < N_COLS; ack_col = ack_col + 1) begin : gen_ack_col
                localparam integer ACK_INDEX = ack_row*N_COLS + ack_col;
                assign req_ack[ACK_INDEX] = batch_accept &&
                    (batch_row == ACK_ROW_VALUE) && batch_col_mask[ack_col];
            end
        end
    endgenerate

    always @(posedge clk) begin
        if (rst) begin
            batch_valid    <= 1'b0;
            batch_row      <= {ROW_W{1'b0}};
            batch_col_mask <= {N_COLS{1'b0}};
            row_rr_ptr     <= {ROW_W{1'b0}};
        end else begin
            if (batch_valid) begin
                if (batch_ready) begin
                    // The serializer snapshots this batch on the same edge.
                    batch_valid <= 1'b0;

                    if (batch_row == (N_ROWS - 1)) begin
                        row_rr_ptr <= {ROW_W{1'b0}};
                    end else begin
                        row_rr_ptr <= batch_row + 1'b1;
                    end
                end
            end else if (batch_ready && grant_valid) begin
                // Do not prefetch while the serializer is busy; this lets a
                // waiting row accumulate a longer and more efficient burst.
                batch_valid    <= 1'b1;
                batch_row      <= grant_row;
                batch_col_mask <= grant_col_mask;
            end
        end
    end

endmodule
