`timescale 1ns / 1ps

// Receiver for the synchronous word-serial AER frame format.
//
//   2'b00 ROW_HEAD : data contains a row address and opens a frame
//   2'b01 COL      : data contains a column address
//   2'b10 COL_LAST : data contains the final column and closes the frame
//   2'b11 REPEAT   : reserved in the MVP; counted as an error and aborts
//                   the current frame
//
// The decoded event output is a one-entry valid/ready buffer. Consequently,
// input stalls whenever an unconsumed event occupies that buffer. If the old
// event is consumed while a valid COL/COL_LAST word is accepted, the new event
// replaces it without inserting a bubble.
module aer_frame_rx #(
    parameter integer N_ROWS = 16,
    parameter integer N_COLS = 16,
    parameter integer ROW_W  = $clog2(N_ROWS),
    parameter integer COL_W  = $clog2(N_COLS),
    parameter integer DATA_W = (ROW_W > COL_W) ? ROW_W : COL_W
) (
    input  wire                  clk,
    input  wire                  rst,

    input  wire                  in_valid,
    output wire                  in_ready,
    input  wire [1:0]            in_tag,
    input  wire [DATA_W-1:0]     in_data,

    output reg                   out_valid,
    input  wire                  out_ready,
    output reg  [ROW_W-1:0]      out_row,
    output reg  [COL_W-1:0]      out_col,

    output reg  [31:0]           protocol_error_count
);

    localparam [1:0] TAG_ROW_HEAD = 2'b00;
    localparam [1:0] TAG_COL      = 2'b01;
    localparam [1:0] TAG_COL_LAST = 2'b10;
    localparam [1:0] TAG_REPEAT   = 2'b11;

    // The extra comparison bit preserves limits such as 16 when DATA_W is 4.
    localparam [DATA_W:0] N_ROWS_LIMIT = N_ROWS;
    localparam [DATA_W:0] N_COLS_LIMIT = N_COLS;

    reg                 row_active;
    reg [ROW_W-1:0]     current_row;

    wire row_in_range;
    wire col_in_range;

    assign row_in_range = ({1'b0, in_data} < N_ROWS_LIMIT);
    assign col_in_range = ({1'b0, in_data} < N_COLS_LIMIT);

    // A consumed output may be replaced by an input event on the same edge.
    assign in_ready = !out_valid || out_ready;

    always @(posedge clk) begin
        if (rst) begin
            row_active <= 1'b0;
            current_row <= {ROW_W{1'b0}};
            out_valid <= 1'b0;
            out_row <= {ROW_W{1'b0}};
            out_col <= {COL_W{1'b0}};
            protocol_error_count <= 32'd0;
        end else begin
            // Default behavior after an output handshake. A newly decoded
            // event below overrides this assignment and fills the slot again.
            if (out_valid && out_ready) begin
                out_valid <= 1'b0;
            end

            if (in_valid && in_ready) begin
                case (in_tag)
                    TAG_ROW_HEAD: begin
                        if (!row_in_range) begin
                            // An invalid header cannot establish context.
                            protocol_error_count <= protocol_error_count + 32'd1;
                            row_active <= 1'b0;
                        end else begin
                            // A new header in an unfinished frame is malformed,
                            // but the valid header is also the resync point.
                            if (row_active) begin
                                protocol_error_count <= protocol_error_count + 32'd1;
                            end
                            current_row <= in_data[ROW_W-1:0];
                            row_active <= 1'b1;
                        end
                    end

                    TAG_COL: begin
                        if (!row_active || !col_in_range) begin
                            protocol_error_count <= protocol_error_count + 32'd1;
                        end else begin
                            out_row <= current_row;
                            out_col <= in_data[COL_W-1:0];
                            out_valid <= 1'b1;
                        end
                    end

                    TAG_COL_LAST: begin
                        if (!row_active || !col_in_range) begin
                            protocol_error_count <= protocol_error_count + 32'd1;
                        end else begin
                            out_row <= current_row;
                            out_col <= in_data[COL_W-1:0];
                            out_valid <= 1'b1;
                        end

                        // COL_LAST terminates the frame even when its column
                        // address is malformed.
                        row_active <= 1'b0;
                    end

                    TAG_REPEAT: begin
                        // REPEAT is deliberately unsupported in the MVP.
                        protocol_error_count <= protocol_error_count + 32'd1;
                        row_active <= 1'b0;
                    end

                    default: begin
                        protocol_error_count <= protocol_error_count + 32'd1;
                        row_active <= 1'b0;
                    end
                endcase
            end
        end
    end

endmodule
