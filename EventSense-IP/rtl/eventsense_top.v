`timescale 1ns / 1ps

module eventsense_top #(
    parameter SAMPLE_WIDTH = 12,
    parameter INTERNAL_WIDTH = 16,
    parameter BASELINE_SHIFT = 5,
    parameter FREEZE_THRESHOLD = 60,
    parameter EVENT_THRESHOLD = 90
) (
    input wire clk,
    input wire rst,
    input wire in_valid,
    input wire [SAMPLE_WIDTH-1:0] sample_in,
    output wire out_valid,
    output wire [SAMPLE_WIDTH-1:0] smooth_out,
    output wire signed [INTERNAL_WIDTH-1:0] baseline_out,
    output wire signed [INTERNAL_WIDTH-1:0] corrected_out,
    output wire freeze_baseline,
    output wire event_flag,
    output wire signed [INTERNAL_WIDTH-1:0] event_value
);

    wire ma_valid;
    wire baseline_valid;

    moving_average #(
        .WIDTH(SAMPLE_WIDTH)
    ) u_moving_average (
        .clk(clk),
        .rst(rst),
        .in_valid(in_valid),
        .sample_in(sample_in),
        .out_valid(ma_valid),
        .smooth_out(smooth_out)
    );

    baseline_tracker #(
        .SAMPLE_WIDTH(SAMPLE_WIDTH),
        .INTERNAL_WIDTH(INTERNAL_WIDTH),
        .BASELINE_SHIFT(BASELINE_SHIFT),
        .FREEZE_THRESHOLD(FREEZE_THRESHOLD)
    ) u_baseline_tracker (
        .clk(clk),
        .rst(rst),
        .in_valid(ma_valid),
        .smooth_in(smooth_out),
        .out_valid(baseline_valid),
        .baseline_out(baseline_out),
        .corrected_out(corrected_out),
        .freeze_out(freeze_baseline)
    );

    event_detector #(
        .INTERNAL_WIDTH(INTERNAL_WIDTH),
        .EVENT_THRESHOLD(EVENT_THRESHOLD)
    ) u_event_detector (
        .clk(clk),
        .rst(rst),
        .in_valid(baseline_valid),
        .corrected_in(corrected_out),
        .out_valid(out_valid),
        .event_flag(event_flag),
        .event_value(event_value)
    );

endmodule

