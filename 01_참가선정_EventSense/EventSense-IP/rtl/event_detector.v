`timescale 1ns / 1ps

module event_detector #(
    parameter INTERNAL_WIDTH = 16,
    parameter EVENT_THRESHOLD = 90
) (
    input wire clk,
    input wire rst,
    input wire in_valid,
    input wire signed [INTERNAL_WIDTH-1:0] corrected_in,
    output reg out_valid,
    output reg event_flag,
    output reg signed [INTERNAL_WIDTH-1:0] event_value
);

    reg signed [INTERNAL_WIDTH-1:0] last_event_value;
    localparam [INTERNAL_WIDTH-1:0] EVENT_THRESHOLD_VALUE = EVENT_THRESHOLD;

    wire signed [INTERNAL_WIDTH-1:0] delta;
    wire [INTERNAL_WIDTH-1:0] abs_delta;
    wire event_next;

    assign delta = corrected_in - last_event_value;
    assign abs_delta = delta[INTERNAL_WIDTH-1] ? (~delta + 1'b1) : delta;
    assign event_next = abs_delta >= EVENT_THRESHOLD_VALUE;

    always @(posedge clk) begin
        if (rst) begin
            last_event_value <= {INTERNAL_WIDTH{1'b0}};
            event_value <= {INTERNAL_WIDTH{1'b0}};
            event_flag <= 1'b0;
            out_valid <= 1'b0;
        end else begin
            out_valid <= in_valid;
            event_flag <= 1'b0;

            if (in_valid) begin
                if (event_next) begin
                    last_event_value <= corrected_in;
                    event_value <= corrected_in;
                    event_flag <= 1'b1;
                end else begin
                    event_value <= last_event_value;
                end
            end
        end
    end

endmodule
