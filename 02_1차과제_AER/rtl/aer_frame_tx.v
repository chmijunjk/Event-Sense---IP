// AER V2 row-burst frame transmitter
// ----------------------------------
// Contract:
//   * Accepts one row and a non-empty column mask when in_valid && in_ready.
//   * Emits ROW_HEAD (tag 2'b00), followed by columns in ascending order.
//   * Intermediate columns use COL (2'b01); the final column uses
//     COL_LAST (2'b10).
//   * out_valid, out_tag, and out_data remain stable while out_ready is low.
//   * An accepted empty column mask is a no-op and emits no frame.
//   * REPEAT (tag 2'b11) is intentionally not generated.
//   * rst is synchronous and active high; reset abandons any partial frame.
//
// Assumptions:
//   * N_ROWS and N_COLS are at least 2. Input row values are in range.
//   * DATA_W is at least ROW_W and COL_W. Unused data MSBs are zero-filled.

module aer_frame_tx #(
    parameter integer N_ROWS = 16,
    parameter integer N_COLS = 16,
    parameter integer ROW_W  = $clog2(N_ROWS),
    parameter integer COL_W  = $clog2(N_COLS),
    parameter integer DATA_W = (ROW_W > COL_W) ? ROW_W : COL_W
) (
    input  wire                     clk,
    input  wire                     rst,

    input  wire                     in_valid,
    output wire                     in_ready,
    input  wire [ROW_W-1:0]         in_row,
    input  wire [N_COLS-1:0]        in_col_mask,

    output reg                      out_valid,
    input  wire                     out_ready,
    output reg  [1:0]               out_tag,
    output reg  [DATA_W-1:0]        out_data
);

    localparam [1:0] TAG_ROW_HEAD = 2'b00;
    localparam [1:0] TAG_COL      = 2'b01;
    localparam [1:0] TAG_COL_LAST = 2'b10;

    localparam [1:0] ST_IDLE      = 2'd0;
    localparam [1:0] ST_ROW_HEAD  = 2'd1;
    localparam [1:0] ST_COLUMN    = 2'd2;

    reg [1:0]        state;
    reg [ROW_W-1:0]  row_reg;
    reg [N_COLS-1:0] col_mask_reg;

    reg [COL_W-1:0] selected_col;
    reg             selected_col_valid;
    reg             multiple_cols;
    integer         col_index;

    assign in_ready = (state == ST_IDLE);

    // Priority encoder: choose the lowest-numbered pending column. Tracking
    // whether another bit is set also determines COL versus COL_LAST.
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

    // Outputs depend only on registered transaction state. Consequently, no
    // output field can change during a downstream stall.
    always @* begin
        out_valid = 1'b0;
        out_tag   = TAG_ROW_HEAD;
        out_data  = {DATA_W{1'b0}};

        case (state)
            ST_ROW_HEAD: begin
                out_valid = 1'b1;
                out_tag   = TAG_ROW_HEAD;
                out_data[ROW_W-1:0] = row_reg;
            end

            ST_COLUMN: begin
                out_valid = selected_col_valid;
                out_tag   = multiple_cols ? TAG_COL : TAG_COL_LAST;
                out_data[COL_W-1:0] = selected_col;
            end

            default: begin
                out_valid = 1'b0;
            end
        endcase
    end

    always @(posedge clk) begin
        if (rst) begin
            state        <= ST_IDLE;
            row_reg      <= {ROW_W{1'b0}};
            col_mask_reg <= {N_COLS{1'b0}};
        end else begin
            case (state)
                ST_IDLE: begin
                    if (in_valid && in_ready) begin
                        if (|in_col_mask) begin
                            row_reg      <= in_row;
                            col_mask_reg <= in_col_mask;
                            state        <= ST_ROW_HEAD;
                        end else begin
                            // Empty masks are accepted but deliberately emit
                            // no ROW_HEAD and leave the transmitter idle.
                            col_mask_reg <= {N_COLS{1'b0}};
                        end
                    end
                end

                ST_ROW_HEAD: begin
                    if (out_valid && out_ready) begin
                        state <= ST_COLUMN;
                    end
                end

                ST_COLUMN: begin
                    // Defensive recovery; a zero mask cannot normally reach
                    // this state through the input contract.
                    if (!selected_col_valid) begin
                        state <= ST_IDLE;
                    end else if (out_valid && out_ready) begin
                        if (multiple_cols) begin
                            col_mask_reg[selected_col] <= 1'b0;
                        end else begin
                            col_mask_reg <= {N_COLS{1'b0}};
                            state        <= ST_IDLE;
                        end
                    end
                end

                default: begin
                    state        <= ST_IDLE;
                    col_mask_reg <= {N_COLS{1'b0}};
                end
            endcase
        end
    end

endmodule
