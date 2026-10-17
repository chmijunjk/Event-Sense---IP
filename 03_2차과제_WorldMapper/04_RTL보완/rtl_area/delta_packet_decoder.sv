`timescale 1ns/1ps

// DELTA DVS 32-bit packet decoder.
//
// The sensor sends column context words followed by group words.  A group
// word can describe up to sixteen pixel events.  This block expands those
// masks into a valid/ready stream containing one event per clock cycle.
// Multi-group polarity follows the DELTA packet definition:
//   mask[7:0]   -> group 1, polarity bit 16
//   mask[15:8]  -> group 2, polarity bit 17
//
// frame_start marks the cycle that accepts the first COLUMN of a new frame
// (a frame number different from the current one, or the first COLUMN after
// reset).  A packet is accepted only when both masks are empty, so every
// event of the previous frame has already left the decoder in that cycle and
// no event of the new frame can reach the mapper before the next-but-one
// cycle.  The orientation block switches its registers on this edge.
//
// Area revision: that COLUMN is also held while cfg_busy is high, i.e. while
// an event of the previous frame is still in a mapper stage that reads the
// orientation.  The mapper therefore needs no per-event copy of it.  The wait
// is at most three cycles plus memory stalls, once per frame.
module delta_packet_decoder #(
    parameter integer SENSOR_W = 960,
    parameter integer SENSOR_H = 720
) (
    input  wire         clk,
    input  wire         rst_n,

    input  wire         pkt_valid,
    output wire         pkt_ready,
    input  wire [31:0]  pkt_data,

    output wire         event_valid,
    input  wire         event_ready,
    output wire [9:0]   event_x,
    output wire [9:0]   event_y,
    output wire         event_polarity,
    output wire [7:0]   event_frame,

    output wire         frame_start,
    output wire [7:0]   frame_start_id,
    input  wire         cfg_busy,

    output reg  [31:0]  packet_count,
    output reg  [31:0]  event_count,
    output reg  [31:0]  format_error_count
);

    localparam [5:0] TYPE_COLUMN    = 6'd1;
    localparam [5:0] TYPE_TIMESTAMP = 6'd2;
    localparam [5:0] TYPE_FRAME_END = 6'd3;

    reg [10:0] current_column;
    reg [7:0]  current_frame;
    reg        current_mirror;
    reg        frame_seen;

    reg [6:0] group1_addr;
    reg [6:0] group2_addr;
    reg [7:0] group1_mask;
    reg [7:0] group2_mask;
    reg       group1_polarity;
    reg       group2_polarity;

    wire masks_empty = (group1_mask == 8'd0) && (group2_mask == 8'd0);
    wire new_frame_column = (pkt_data[31:26] == TYPE_COLUMN) &&
                            (!frame_seen || (pkt_data[18:11] != current_frame));
    assign pkt_ready = masks_empty && !(new_frame_column && cfg_busy);

    reg [2:0] selected_bit;
    reg [6:0] selected_group;
    reg       selected_polarity;
    integer   scan_index;
    reg       found_bit;

    always @* begin
        selected_bit = 3'd0;
        selected_group = group1_addr;
        selected_polarity = group1_polarity;
        found_bit = 1'b0;

        for (scan_index = 0; scan_index < 8; scan_index = scan_index + 1) begin
            if (!found_bit && group1_mask[scan_index]) begin
                selected_bit = scan_index[2:0];
                selected_group = group1_addr;
                selected_polarity = group1_polarity;
                found_bit = 1'b1;
            end
        end

        if (!found_bit) begin
            for (scan_index = 0; scan_index < 8; scan_index = scan_index + 1) begin
                if (!found_bit && group2_mask[scan_index]) begin
                    selected_bit = scan_index[2:0];
                    selected_group = group2_addr;
                    selected_polarity = group2_polarity;
                    found_bit = 1'b1;
                end
            end
        end
    end

    assign event_valid = found_bit;
    assign event_x = current_column[9:0];
    assign event_y = {selected_group, 3'b000} + selected_bit;
    assign event_polarity = selected_polarity;
    assign event_frame = current_frame;

    wire [5:0] packet_type = pkt_data[31:26];
    wire [4:0] group_offset = pkt_data[30:26];
    wire [6:0] incoming_group = pkt_data[24:18];
    wire [7:0] incoming_mask1 = pkt_data[7:0];
    wire [7:0] incoming_mask2 = pkt_data[15:8];
    wire [7:0] single_combined_mask = incoming_mask1 | incoming_mask2;

    wire column_accept = pkt_valid && pkt_ready && (packet_type == TYPE_COLUMN);
    assign frame_start_id = pkt_data[18:11];
    assign frame_start = column_accept &&
                         (!frame_seen || (frame_start_id != current_frame));

    reg [7:0] next_group1_mask;
    reg [7:0] next_group2_mask;

    always @* begin
        next_group1_mask = group1_mask;
        next_group2_mask = group2_mask;
        if (event_valid && event_ready) begin
            if (group1_mask != 8'd0)
                next_group1_mask[selected_bit] = 1'b0;
            else
                next_group2_mask[selected_bit] = 1'b0;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            current_column <= 11'd0;
            current_frame <= 8'd0;
            current_mirror <= 1'b0;
            frame_seen <= 1'b0;
            group1_addr <= 7'd0;
            group2_addr <= 7'd0;
            group1_mask <= 8'd0;
            group2_mask <= 8'd0;
            group1_polarity <= 1'b0;
            group2_polarity <= 1'b0;
            packet_count <= 32'd0;
            event_count <= 32'd0;
            format_error_count <= 32'd0;
        end else begin
            group1_mask <= next_group1_mask;
            group2_mask <= next_group2_mask;

            if (event_valid && event_ready)
                event_count <= event_count + 32'd1;

            if (pkt_valid && pkt_ready) begin
                packet_count <= packet_count + 32'd1;

                if (packet_type == TYPE_COLUMN) begin
                    frame_seen <= 1'b1;
                    current_mirror <= pkt_data[23];
                    current_frame <= pkt_data[18:11];
                    current_column <= pkt_data[10:0];
                    if (pkt_data[10:0] >= SENSOR_W)
                        format_error_count <= format_error_count + 32'd1;
                end else if (pkt_data[31]) begin
                    group1_addr <= incoming_group;

                    if (group_offset == 5'd0) begin
                        // SGROUP carries separate OFF and ON masks for one
                        // eight-row group.  Preserve both polarities even if
                        // the same pixel appears in both masks.
                        group1_mask <= incoming_mask2;
                        group2_mask <= incoming_mask1;
                        group2_addr <= incoming_group;
                        group1_polarity <= 1'b0;
                        group2_polarity <= 1'b1;
                        if (single_combined_mask == 8'd0)
                            format_error_count <= format_error_count + 32'd1;
                    end else begin
                        group1_mask <= incoming_mask1;
                        group2_mask <= incoming_mask2;
                        group1_polarity <= pkt_data[16];
                        group2_polarity <= pkt_data[17];
                        if (current_mirror)
                            group2_addr <= incoming_group - group_offset;
                        else
                            group2_addr <= incoming_group + group_offset;
                        if ((incoming_mask1 == 8'd0) && (incoming_mask2 == 8'd0))
                            format_error_count <= format_error_count + 32'd1;
                    end

                    if (({incoming_group, 3'b000} >= SENSOR_H) ||
                        ((group_offset != 0) &&
                         (current_mirror ?
                          ({(incoming_group - group_offset), 3'b000} >= SENSOR_H) :
                          ({(incoming_group + group_offset), 3'b000} >= SENSOR_H))))
                        format_error_count <= format_error_count + 32'd1;
                end else if ((packet_type == TYPE_TIMESTAMP) ||
                             (packet_type == TYPE_FRAME_END)) begin
                    // Metadata words do not generate events.
                end else begin
                    format_error_count <= format_error_count + 32'd1;
                end
            end
        end
    end

endmodule
