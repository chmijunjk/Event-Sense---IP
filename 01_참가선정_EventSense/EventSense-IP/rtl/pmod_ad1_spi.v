`timescale 1ns / 1ps

// SPI master for Digilent Pmod AD1 (2x AD7476A, 12-bit ADC).
//
// Frame: CS low for exactly 16 SCLK falling edges. The ADC launches a bit on
// CS falling edge and on every SCLK falling edge (4 leading zeros + 12 data
// bits, MSB first). We capture SDATA in the same clk cycle that drives each
// SCLK falling edge: the pin still carries the previously launched bit
// (AD7476A data-access delay > 0), so the sample point sits a half SCLK
// period inside the stable window.
//
// CLK_DIV = system clocks per SCLK period (default 100 MHz / 10 = 10 MHz,
// below the 20 MHz maximum of the AD7476A).
module pmod_ad1_spi #(
    parameter CLK_DIV = 10
) (
    input wire clk,
    input wire rst,
    input wire start,
    output reg busy,
    output reg done,
    output reg [11:0] data0,
    output reg [11:0] data1,
    // Pmod AD1 pins
    output reg cs_n,
    output reg sclk,
    input wire sdata0,
    input wire sdata1
);

    localparam HALF = CLK_DIV / 2;

    localparam STATE_IDLE  = 2'd0;
    localparam STATE_LEAD  = 2'd1;  // CS low, SCLK still high (half period)
    localparam STATE_SHIFT = 2'd2;
    localparam STATE_TRAIL = 2'd3;  // last low half done, raise CS

    reg [1:0] state;
    reg [$clog2(HALF)-1:0] div_cnt;
    reg [4:0] fall_cnt;  // 0..16 falling edges
    reg [15:0] shift0;
    reg [15:0] shift1;

    always @(posedge clk) begin
        if (rst) begin
            state <= STATE_IDLE;
            cs_n <= 1'b1;
            sclk <= 1'b1;
            busy <= 1'b0;
            done <= 1'b0;
            div_cnt <= 0;
            fall_cnt <= 5'd0;
            shift0 <= 16'd0;
            shift1 <= 16'd0;
            data0 <= 12'd0;
            data1 <= 12'd0;
        end else begin
            done <= 1'b0;

            case (state)
                STATE_IDLE: begin
                    cs_n <= 1'b1;
                    sclk <= 1'b1;
                    if (start) begin
                        busy <= 1'b1;
                        cs_n <= 1'b0;
                        div_cnt <= 0;
                        fall_cnt <= 5'd0;
                        state <= STATE_LEAD;
                    end
                end

                STATE_LEAD: begin
                    // Half period of SCLK-high after CS assert, then first
                    // falling edge (capturing the leading zero launched by CS).
                    if (div_cnt == HALF - 1) begin
                        div_cnt <= 0;
                        sclk <= 1'b0;
                        shift0 <= {shift0[14:0], sdata0};
                        shift1 <= {shift1[14:0], sdata1};
                        fall_cnt <= 5'd1;
                        state <= STATE_SHIFT;
                    end else begin
                        div_cnt <= div_cnt + 1'b1;
                    end
                end

                STATE_SHIFT: begin
                    if (div_cnt == HALF - 1) begin
                        div_cnt <= 0;
                        if (sclk == 1'b0) begin
                            // rising edge
                            sclk <= 1'b1;
                            if (fall_cnt == 5'd16) begin
                                state <= STATE_TRAIL;
                            end
                        end else begin
                            // falling edge: capture bit launched by previous edge
                            sclk <= 1'b0;
                            shift0 <= {shift0[14:0], sdata0};
                            shift1 <= {shift1[14:0], sdata1};
                            fall_cnt <= fall_cnt + 1'b1;
                        end
                    end else begin
                        div_cnt <= div_cnt + 1'b1;
                    end
                end

                STATE_TRAIL: begin
                    cs_n <= 1'b1;
                    busy <= 1'b0;
                    data0 <= shift0[11:0];
                    data1 <= shift1[11:0];
                    done <= 1'b1;
                    state <= STATE_IDLE;
                end

                default: state <= STATE_IDLE;
            endcase
        end
    end

endmodule
