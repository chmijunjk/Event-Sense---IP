// Flat-address serializer for the V1-row-F0 protocol baseline.
//
// The input transaction matches aer_frame_tx: one row plus a non-empty mask
// of pending columns. This module snapshots that transaction and emits one
// flat {row, col} word per set bit, in ascending column order. It deliberately
// has no event FIFO and generates no framing words.

module aer_flat_burst_tx #(
    parameter integer N_ROWS = 16,
    parameter integer N_COLS = 16,
    parameter integer ROW_W  = $clog2(N_ROWS),
    parameter integer COL_W  = $clog2(N_COLS),
    parameter integer ADDR_W = ROW_W + COL_W
) (
    input  wire                     clk,
    input  wire                     rst,

    input  wire                     in_valid,
    output wire                     in_ready,
    input  wire [ROW_W-1:0]         in_row,
    input  wire [N_COLS-1:0]        in_col_mask,

    output wire                     out_valid,
    input  wire                     out_ready,
    output wire [ADDR_W-1:0]        out_addr
);

    reg                 active;
    reg [ROW_W-1:0]     row_reg;
    reg [N_COLS-1:0]    col_mask_reg;

    reg [COL_W-1:0] selected_col;
    reg             selected_col_valid;
    reg             multiple_cols;
    integer         col_index;

    assign in_ready  = !active;
    assign out_valid = active && selected_col_valid;
    assign out_addr  = {row_reg, selected_col};

    // Lowest set column is emitted first. multiple_cols determines whether
    // clearing this bit leaves another event in the stored row transaction.
    always @* begin
        selected_col       = {COL_W{1'b0}};
        selected_col_valid = 1'b0;
        multiple_cols      = 1'b0;

        for (col_index = 0; col_index < N_COLS; col_index = col_index + 1) begin
            if (col_mask_reg[col_index]) begin
                if (!selected_col_valid) begin
                    selected_col       = col_index;
                    selected_col_valid = 1'b1;
                end else begin
                    multiple_cols = 1'b1;
                end
            end
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            active       <= 1'b0;
            row_reg      <= {ROW_W{1'b0}};
            col_mask_reg <= {N_COLS{1'b0}};
        end else if (!active) begin
            if (in_valid && in_ready) begin
                if (|in_col_mask) begin
                    active       <= 1'b1;
                    row_reg      <= in_row;
                    col_mask_reg <= in_col_mask;
                end else begin
                    // Empty masks are accepted as no-ops for defensive use.
                    col_mask_reg <= {N_COLS{1'b0}};
                end
            end
        end else if (!selected_col_valid) begin
            // Defensive recovery; a legal accepted mask is never empty here.
            active <= 1'b0;
        end else if (out_valid && out_ready) begin
            if (multiple_cols) begin
                col_mask_reg[selected_col] <= 1'b0;
            end else begin
                active       <= 1'b0;
                col_mask_reg <= {N_COLS{1'b0}};
            end
        end
    end

endmodule
