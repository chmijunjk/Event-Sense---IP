`timescale 1ns / 1ps

module baseline_tracker #(
    parameter SAMPLE_WIDTH = 12,
    parameter INTERNAL_WIDTH = 16,
    parameter BASELINE_SHIFT = 5,
    parameter FREEZE_THRESHOLD = 60
) (
    input wire clk,
    input wire rst,
    input wire in_valid,
    input wire [SAMPLE_WIDTH-1:0] smooth_in,
    output reg out_valid,
    output reg signed [INTERNAL_WIDTH-1:0] baseline_out,
    output reg signed [INTERNAL_WIDTH-1:0] corrected_out,
    output reg freeze_out
);

    reg initialized;
    reg signed [INTERNAL_WIDTH-1:0] baseline;
    localparam [INTERNAL_WIDTH-1:0] FREEZE_THRESHOLD_VALUE = FREEZE_THRESHOLD;

    wire signed [INTERNAL_WIDTH-1:0] smooth_ext;
    wire signed [INTERNAL_WIDTH-1:0] diff;
    wire signed [INTERNAL_WIDTH-1:0] update_step;
    wire [INTERNAL_WIDTH-1:0] abs_diff;
    wire freeze_baseline;
    wire signed [INTERNAL_WIDTH-1:0] baseline_next;
    wire signed [INTERNAL_WIDTH-1:0] corrected_next;

    assign smooth_ext = {{(INTERNAL_WIDTH-SAMPLE_WIDTH){1'b0}}, smooth_in};
    assign diff = smooth_ext - baseline;
    assign update_step = diff >>> BASELINE_SHIFT;
    assign abs_diff = diff[INTERNAL_WIDTH-1] ? (~diff + 1'b1) : diff;
    assign freeze_baseline = abs_diff > FREEZE_THRESHOLD_VALUE;
    assign baseline_next = freeze_baseline ? baseline : (baseline + update_step);
    assign corrected_next = smooth_ext - baseline_next;

    always @(posedge clk) begin
        if (rst) begin
            initialized <= 1'b0;
            baseline <= {INTERNAL_WIDTH{1'b0}};
            baseline_out <= {INTERNAL_WIDTH{1'b0}};
            corrected_out <= {INTERNAL_WIDTH{1'b0}};
            freeze_out <= 1'b0;
            out_valid <= 1'b0;
        end else begin
            out_valid <= in_valid;
            if (in_valid) begin
                if (!initialized) begin
                    initialized <= 1'b1;
                    baseline <= smooth_ext;
                    baseline_out <= smooth_ext;
                    corrected_out <= {INTERNAL_WIDTH{1'b0}};
                    freeze_out <= 1'b0;
                end else begin
                    baseline <= baseline_next;
                    baseline_out <= baseline_next;
                    corrected_out <= corrected_next;
                    freeze_out <= freeze_baseline;
                end
            end
        end
    end

endmodule
