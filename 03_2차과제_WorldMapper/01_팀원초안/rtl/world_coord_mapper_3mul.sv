`timescale 1ns/1ps

// Fixed-point pixel-to-world coordinate mapper.
//
// The camera position is fixed.  Direction changes are represented by sine
// and cosine configuration coefficients.  A three-multiplier rotation
// reduces multiplier count from four to three:
//   p = cos * (u + v)
//   q = (sin - cos) * u
//   r = (sin + cos) * v
//   x' = p - r, y' = p + q
// Coefficients use signed Q1.14 format.  The pipeline accepts one event per
// clock and applies backpressure as a unit when its output is blocked.
module world_coord_mapper_3mul #(
    parameter integer SENSOR_CX = 480,
    parameter integer SENSOR_CY = 360,
    parameter integer WORLD_W   = 4096,
    parameter integer WORLD_H   = 2048,
    parameter integer FRAC_W    = 14
) (
    input  wire                 clk,
    input  wire                 rst_n,

    input  wire                 in_valid,
    output wire                 in_ready,
    input  wire [9:0]           in_x,
    input  wire [9:0]           in_y,
    input  wire                 in_polarity,
    input  wire [7:0]           in_frame,

    input  wire signed [15:0]   cfg_cos_q14,
    input  wire signed [15:0]   cfg_sin_q14,
    input  wire [11:0]          cfg_world_cx,
    input  wire [10:0]          cfg_world_cy,

    output wire                 out_valid,
    input  wire                 out_ready,
    output wire [11:0]          out_world_x,
    output wire [10:0]          out_world_y,
    output wire [22:0]          out_world_addr,
    output wire                 out_polarity,
    output wire [7:0]           out_frame,

    output reg  [31:0]          accepted_count,
    output reg  [31:0]          mapped_count,
    output reg  [31:0]          dropped_count
);

    reg v1, v2, v3, v4;
    wire advance = !v4 || out_ready;
    assign in_ready = advance;

    reg signed [11:0] u1;
    reg signed [11:0] vcoord1;
    reg signed [15:0] cos1;
    reg signed [15:0] sin1;
    reg [11:0] world_cx1;
    reg [10:0] world_cy1;
    reg pol1;
    reg [7:0] frame1;

    reg signed [28:0] p2;
    reg signed [28:0] q2;
    reg signed [28:0] r2;
    reg [11:0] world_cx2;
    reg [10:0] world_cy2;
    reg pol2;
    reg [7:0] frame2;

    reg signed [29:0] xrot3;
    reg signed [29:0] yrot3;
    reg [11:0] world_cx3;
    reg [10:0] world_cy3;
    reg pol3;
    reg [7:0] frame3;

    reg [11:0] world_x4;
    reg [10:0] world_y4;
    reg pol4;
    reg [7:0] frame4;

    wire signed [12:0] sum_uv1 = u1 + vcoord1;
    wire signed [16:0] sin_minus_cos1 = sin1 - cos1;
    wire signed [16:0] sin_plus_cos1 = sin1 + cos1;

    function automatic signed [30:0] round_q14;
        input signed [29:0] value;
        reg signed [30:0] widened;
        begin
            widened = value;
            // Arithmetic right shift floors negative values.  Adding half an
            // LSB before the shift implements nearest-integer rounding for
            // both signs and keeps exact negative integers unchanged.
            round_q14 = (widened + (31'sd1 <<< (FRAC_W-1))) >>> FRAC_W;
        end
    endfunction

    wire signed [30:0] x_pixels3 = round_q14(xrot3);
    wire signed [30:0] y_pixels3 = round_q14(yrot3);
    wire signed [31:0] world_x_signed3 = $signed({1'b0, world_cx3}) + x_pixels3;
    wire signed [31:0] world_y_signed3 = $signed({1'b0, world_cy3}) + y_pixels3;
    wire coord_in_range3 = (world_x_signed3 >= 0) &&
                           (world_x_signed3 < WORLD_W) &&
                           (world_y_signed3 >= 0) &&
                           (world_y_signed3 < WORLD_H);

    assign out_valid = v4;
    assign out_world_x = world_x4;
    assign out_world_y = world_y4;
    assign out_world_addr = {world_y4, world_x4};
    assign out_polarity = pol4;
    assign out_frame = frame4;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            v1 <= 1'b0;
            v2 <= 1'b0;
            v3 <= 1'b0;
            v4 <= 1'b0;
            accepted_count <= 32'd0;
            mapped_count <= 32'd0;
            dropped_count <= 32'd0;
        end else if (advance) begin
            v1 <= in_valid;
            if (in_valid) begin
                u1 <= $signed({1'b0, in_x}) - SENSOR_CX;
                vcoord1 <= $signed({1'b0, in_y}) - SENSOR_CY;
                cos1 <= cfg_cos_q14;
                sin1 <= cfg_sin_q14;
                world_cx1 <= cfg_world_cx;
                world_cy1 <= cfg_world_cy;
                pol1 <= in_polarity;
                frame1 <= in_frame;
                accepted_count <= accepted_count + 32'd1;
            end

            v2 <= v1;
            if (v1) begin
                p2 <= $signed(cos1) * $signed(sum_uv1);
                q2 <= $signed(sin_minus_cos1) * $signed(u1);
                r2 <= $signed(sin_plus_cos1) * $signed(vcoord1);
                world_cx2 <= world_cx1;
                world_cy2 <= world_cy1;
                pol2 <= pol1;
                frame2 <= frame1;
            end

            v3 <= v2;
            if (v2) begin
                xrot3 <= $signed(p2) - $signed(r2);
                yrot3 <= $signed(p2) + $signed(q2);
                world_cx3 <= world_cx2;
                world_cy3 <= world_cy2;
                pol3 <= pol2;
                frame3 <= frame2;
            end

            v4 <= v3 && coord_in_range3;
            if (v3) begin
                if (coord_in_range3) begin
                    world_x4 <= world_x_signed3[11:0];
                    world_y4 <= world_y_signed3[10:0];
                    pol4 <= pol3;
                    frame4 <= frame3;
                end else begin
                    dropped_count <= dropped_count + 32'd1;
                end
            end

            if (v4)
                mapped_count <= mapped_count + 32'd1;
        end
    end

endmodule
