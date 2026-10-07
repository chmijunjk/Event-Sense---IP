`timescale 1ns/1ps

// Top-level DELTA AER pixel-to-world memory address generator.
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

    input  wire signed [15:0]  cfg_cos_q14,
    input  wire signed [15:0]  cfg_sin_q14,
    input  wire [11:0]         cfg_world_cx,
    input  wire [10:0]         cfg_world_cy,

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
        .packet_count(packet_count),
        .event_count(decoded_event_count),
        .format_error_count(format_error_count)
    );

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
        .cfg_cos_q14(cfg_cos_q14),
        .cfg_sin_q14(cfg_sin_q14),
        .cfg_world_cx(cfg_world_cx),
        .cfg_world_cy(cfg_world_cy),
        .out_valid(mem_valid),
        .out_ready(mem_ready),
        .out_world_x(mem_world_x),
        .out_world_y(mem_world_y),
        .out_world_addr(mem_addr),
        .out_polarity(mem_polarity),
        .out_frame(mem_frame),
        .accepted_count(mapper_accepted_count),
        .mapped_count(mapped_event_count),
        .dropped_count(dropped_event_count)
    );

endmodule
