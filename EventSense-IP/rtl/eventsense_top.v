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
    output reg [SAMPLE_WIDTH-1:0] smooth_out,
    output reg signed [INTERNAL_WIDTH-1:0] baseline_out,
    output reg signed [INTERNAL_WIDTH-1:0] corrected_out,
    output reg freeze_baseline,
    output wire event_flag,
    output wire signed [INTERNAL_WIDTH-1:0] event_value
);

    wire ma_valid;
    wire baseline_valid;
    wire [SAMPLE_WIDTH-1:0] ma_smooth_out;
    wire signed [INTERNAL_WIDTH-1:0] baseline_stage_out;
    wire signed [INTERNAL_WIDTH-1:0] corrected_stage_out;
    wire freeze_stage_out;

    reg [SAMPLE_WIDTH-1:0] smooth_stage_delay;

    moving_average #(
        .WIDTH(SAMPLE_WIDTH)
    ) u_moving_average (
        .clk(clk),
        .rst(rst),
        .in_valid(in_valid),
        .sample_in(sample_in),
        .out_valid(ma_valid),
        .smooth_out(ma_smooth_out)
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
        .smooth_in(ma_smooth_out),
        .out_valid(baseline_valid),
        .baseline_out(baseline_stage_out),
        .corrected_out(corrected_stage_out),
        .freeze_out(freeze_stage_out)
    );

    event_detector #(
        .INTERNAL_WIDTH(INTERNAL_WIDTH),
        .EVENT_THRESHOLD(EVENT_THRESHOLD)
    ) u_event_detector (
        .clk(clk),
        .rst(rst),
        .in_valid(baseline_valid),
        .corrected_in(corrected_stage_out),
        .out_valid(out_valid),
        .event_flag(event_flag),
        .event_value(event_value)
    );

    always @(posedge clk) begin
        if (rst) begin
            smooth_stage_delay <= {SAMPLE_WIDTH{1'b0}};
            smooth_out <= {SAMPLE_WIDTH{1'b0}};
            baseline_out <= {INTERNAL_WIDTH{1'b0}};
            corrected_out <= {INTERNAL_WIDTH{1'b0}};
            freeze_baseline <= 1'b0;
        end else begin
            if (ma_valid) begin
                smooth_stage_delay <= ma_smooth_out;
            end

            if (baseline_valid) begin
                smooth_out <= smooth_stage_delay;
                baseline_out <= baseline_stage_out;
                corrected_out <= corrected_stage_out;
                freeze_baseline <= freeze_stage_out;
            end
        end
    end

endmodule
