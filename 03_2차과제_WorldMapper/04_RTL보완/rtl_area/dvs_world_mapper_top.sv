`timescale 1ns/1ps

// Top-level DELTA AER pixel-to-world memory address generator.
//
// Area revision 2026-10-17: a new frame's first COLUMN waits until the mapper
// stages that read the orientation are empty, so the mapper reads the active
// orientation directly instead of copying it with every event (-101 flops).
//
// Revision 2026-10-14: the orientation is no longer taken from free-running
// cfg ports.  The host writes the orientation of a tagged frame through the
// cfg_wr_* handshake, and orientation_frame_sync switches it in exactly when
// the decoder accepts the first COLUMN of that frame.  frame_start/frame_id
// tell the host that a frame began so it can write the next one.
module dvs_world_mapper_top #(
    parameter integer SENSOR_W = 960,
    parameter integer SENSOR_H = 720,
    parameter integer WORLD_W  = 4096,
    parameter integer WORLD_H  = 2048
) (
    input  wire                clk,
    input  wire                rst_n,

    input  wire                pkt_valid,
    output wire                pkt_ready,
    input  wire [31:0]         pkt_data,

    input  wire                cfg_wr_valid,
    output wire                cfg_wr_ready,
    input  wire [7:0]          cfg_wr_frame,
    input  wire signed [15:0]  cfg_wr_cos_q14,
    input  wire signed [15:0]  cfg_wr_sin_q14,
    input  wire [11:0]         cfg_wr_world_cx,
    input  wire [10:0]         cfg_wr_world_cy,

    output reg                 frame_start,
    output reg  [7:0]          frame_id,
    output wire [7:0]          cfg_active_frame,
    output wire [7:0]          cfg_miss_count,
    output wire [7:0]          cfg_late_count,

    output wire                mem_valid,
    input  wire                mem_ready,
    output wire [22:0]         mem_addr,
    output wire [11:0]         mem_world_x,
    output wire [10:0]         mem_world_y,
    output wire                mem_polarity,
    output wire [7:0]          mem_frame,

    output wire [31:0]         packet_count,
    output wire [31:0]         decoded_event_count,
    output wire [31:0]         mapped_event_count,
    output wire [31:0]         dropped_event_count,
    output wire [31:0]         format_error_count
);

    wire       event_valid;
    wire       event_ready;
    wire [9:0] event_x;
    wire [9:0] event_y;
    wire       event_polarity;
    wire [7:0] event_frame;
    wire [31:0] mapper_accepted_count;

    wire        decoder_frame_start;
    wire        mapper_busy;
    wire [7:0]  decoder_frame_start_id;
    wire signed [15:0] active_cos_q14;
    wire signed [15:0] active_sin_q14;
    wire [11:0] active_world_cx;
    wire [10:0] active_world_cy;

    delta_packet_decoder #(
        .SENSOR_W(SENSOR_W),
        .SENSOR_H(SENSOR_H)
    ) u_decoder (
        .clk(clk),
        .rst_n(rst_n),
        .pkt_valid(pkt_valid),
        .pkt_ready(pkt_ready),
        .pkt_data(pkt_data),
        .event_valid(event_valid),
        .event_ready(event_ready),
        .event_x(event_x),
        .event_y(event_y),
        .event_polarity(event_polarity),
        .event_frame(event_frame),
        .frame_start(decoder_frame_start),
        .frame_start_id(decoder_frame_start_id),
        .cfg_busy(mapper_busy),
        .packet_count(packet_count),
        .event_count(decoded_event_count),
        .format_error_count(format_error_count)
    );

    orientation_frame_sync u_orientation (
        .clk(clk),
        .rst_n(rst_n),
        .wr_valid(cfg_wr_valid),
        .wr_ready(cfg_wr_ready),
        .wr_frame(cfg_wr_frame),
        .wr_cos_q14(cfg_wr_cos_q14),
        .wr_sin_q14(cfg_wr_sin_q14),
        .wr_world_cx(cfg_wr_world_cx),
        .wr_world_cy(cfg_wr_world_cy),
        .frame_start(decoder_frame_start),
        .frame_start_id(decoder_frame_start_id),
        .cos_q14(active_cos_q14),
        .sin_q14(active_sin_q14),
        .world_cx(active_world_cx),
        .world_cy(active_world_cy),
        .active_frame(cfg_active_frame),
        .miss_count(cfg_miss_count),
        .late_count(cfg_late_count)
    );

    // Registered copy for the host; the orientation switch itself uses the
    // decoder's same-cycle strobe.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            frame_start <= 1'b0;
            frame_id <= 8'd0;
        end else begin
            frame_start <= decoder_frame_start;
            if (decoder_frame_start)
                frame_id <= decoder_frame_start_id;
        end
    end

    world_coord_mapper_3mul #(
        .SENSOR_CX(480),
        .SENSOR_CY(360),
        .WORLD_W(WORLD_W),
        .WORLD_H(WORLD_H),
        .FRAC_W(14)
    ) u_mapper (
        .clk(clk),
        .rst_n(rst_n),
        .in_valid(event_valid),
        .in_ready(event_ready),
        .in_x(event_x),
        .in_y(event_y),
        .in_polarity(event_polarity),
        .in_frame(event_frame),
        .cfg_cos_q14(active_cos_q14),
        .cfg_sin_q14(active_sin_q14),
        .cfg_world_cx(active_world_cx),
        .cfg_world_cy(active_world_cy),
        .out_valid(mem_valid),
        .out_ready(mem_ready),
        .out_world_x(mem_world_x),
        .out_world_y(mem_world_y),
        .out_world_addr(mem_addr),
        .out_polarity(mem_polarity),
        .out_frame(mem_frame),
        .accepted_count(mapper_accepted_count),
        .mapped_count(mapped_event_count),
        .dropped_count(dropped_event_count),
        .busy(mapper_busy)
    );

endmodule
