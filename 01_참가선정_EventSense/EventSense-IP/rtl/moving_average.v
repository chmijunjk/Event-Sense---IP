`timescale 1ns / 1ps

module moving_average #(
    parameter WIDTH = 12
) (
    input wire clk,
    input wire rst,
    input wire in_valid,
    input wire [WIDTH-1:0] sample_in,
    output reg out_valid,
    output reg [WIDTH-1:0] smooth_out
);

    reg [WIDTH-1:0] d0;
    reg [WIDTH-1:0] d1;
    reg [WIDTH-1:0] d2;
    reg initialized;

    wire [WIDTH+1:0] sample_ext;
    wire [WIDTH+1:0] d0_ext;
    wire [WIDTH+1:0] d1_ext;
    wire [WIDTH+1:0] d2_ext;
    wire [WIDTH+1:0] sum4;

    assign sample_ext = {2'b00, sample_in};
    assign d0_ext = {2'b00, d0};
    assign d1_ext = {2'b00, d1};
    assign d2_ext = {2'b00, d2};
    assign sum4 = sample_ext + d0_ext + d1_ext + d2_ext;

    always @(posedge clk) begin
        if (rst) begin
            d0 <= {WIDTH{1'b0}};
            d1 <= {WIDTH{1'b0}};
            d2 <= {WIDTH{1'b0}};
            initialized <= 1'b0;
            smooth_out <= {WIDTH{1'b0}};
            out_valid <= 1'b0;
        end else begin
            out_valid <= in_valid;
            if (in_valid) begin
                if (!initialized) begin
                    initialized <= 1'b1;
                    d0 <= sample_in;
                    d1 <= sample_in;
                    d2 <= sample_in;
                    smooth_out <= sample_in;
                end else begin
                    d2 <= d1;
                    d1 <= d0;
                    d0 <= sample_in;
                    smooth_out <= sum4[WIDTH+1:2];
                end
            end
        end
    end

endmodule
