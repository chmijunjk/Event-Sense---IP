`timescale 1ns/1ps

// Frame-synchronous orientation registers for the world mapper.
//
// The host (IMU fusion, gimbal encoder, or a CPU) writes the orientation of a
// tagged frame into a shadow entry at any time.  The entry becomes active on
// the edge that accepts the first COLUMN of a frame, so every event of a
// frame is mapped with one orientation and the switch never depends on when
// the host write happened inside the frame.
//
// At a frame start with frame number F:
//   shadow pending, tag == F            -> apply (on time)
//   shadow pending, tag before F        -> apply, count as late
//   shadow pending, tag after F         -> keep waiting, count as a miss
//   no shadow pending                   -> keep the previous orientation, miss
// Tags are 8-bit frame numbers compared modulo 256 (window of +/-127 frames).
// The first frame after reset applies any pending entry regardless of tag.
//
// Protocol: frame_start tells the host that frame F began; the host then
// writes the orientation for F+1.  A write always lands and replaces an entry
// that has not been applied yet, so a host that fell one frame behind catches
// up as soon as its next orientation is ready (with a blocking shadow a late
// entry would hold the slot for a whole frame and the lag would persist).  A
// write on the same edge as an apply becomes the next pending entry.
// wr_ready is kept for the handshake and is always high.
module orientation_frame_sync #(
    parameter signed [15:0] RESET_COS_Q14 = 16'sd16384,
    parameter signed [15:0] RESET_SIN_Q14 = 16'sd0,
    parameter [11:0]        RESET_WORLD_CX = 12'd2048,
    parameter [10:0]        RESET_WORLD_CY = 11'd1024
) (
    input  wire               clk,
    input  wire               rst_n,

    input  wire               wr_valid,
    output wire               wr_ready,
    input  wire [7:0]         wr_frame,
    input  wire signed [15:0] wr_cos_q14,
    input  wire signed [15:0] wr_sin_q14,
    input  wire [11:0]        wr_world_cx,
    input  wire [10:0]        wr_world_cy,

    input  wire               frame_start,
    input  wire [7:0]         frame_start_id,

    output reg  signed [15:0] cos_q14,
    output reg  signed [15:0] sin_q14,
    output reg  [11:0]        world_cx,
    output reg  [10:0]        world_cy,

    output reg  [7:0]         active_frame,
    output reg  [7:0]         miss_count,
    output reg  [7:0]         late_count
);

    reg               pending;
    reg [7:0]         pending_frame;
    reg signed [15:0] pending_cos;
    reg signed [15:0] pending_sin;
    reg [11:0]        pending_cx;
    reg [10:0]        pending_cy;
    reg               started;

    assign wr_ready = 1'b1;

    wire [7:0] ahead = pending_frame - frame_start_id;
    wire tag_in_future = (ahead != 8'd0) && !ahead[7];
    wire apply = frame_start && pending && (!started || !tag_in_future);
    wire late = started && (pending_frame != frame_start_id);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pending <= 1'b0;
            pending_frame <= 8'd0;
            pending_cos <= 16'sd0;
            pending_sin <= 16'sd0;
            pending_cx <= 12'd0;
            pending_cy <= 11'd0;
            started <= 1'b0;
            cos_q14 <= RESET_COS_Q14;
            sin_q14 <= RESET_SIN_Q14;
            world_cx <= RESET_WORLD_CX;
            world_cy <= RESET_WORLD_CY;
            active_frame <= 8'd0;
            miss_count <= 8'd0;
            late_count <= 8'd0;
        end else begin
            if (frame_start)
                started <= 1'b1;

            if (apply) begin
                pending <= 1'b0;
                cos_q14 <= pending_cos;
                sin_q14 <= pending_sin;
                world_cx <= pending_cx;
                world_cy <= pending_cy;
                active_frame <= pending_frame;
                if (late && (late_count != 8'hff))
                    late_count <= late_count + 8'd1;
            end else if (frame_start && (miss_count != 8'hff)) begin
                miss_count <= miss_count + 8'd1;
            end

            // Placed after the apply so a write on the apply edge stays
            // pending for the next frame.
            if (wr_valid) begin
                pending <= 1'b1;
                pending_frame <= wr_frame;
                pending_cos <= wr_cos_q14;
                pending_sin <= wr_sin_q14;
                pending_cx <= wr_world_cx;
                pending_cy <= wr_world_cy;
            end
        end
    end

endmodule
