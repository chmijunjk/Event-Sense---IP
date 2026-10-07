`timescale 1ns / 1ps

// Sends a 3-byte packet per detected event over UART: 0xA5, value[15:8],
// value[7:0]. This is the physical proof of the event-compression claim:
// only event samples ever leave the chip.
//
// At 115200 baud a packet takes ~260 us; events arrive at most once per
// sample period (1 ms at 1 kHz), so no FIFO is needed. If a packet were
// still in flight, the new event is dropped and counted in drop_count.
module event_uart_streamer #(
    parameter CLKS_PER_BIT = 868
) (
    input wire clk,
    input wire rst,
    input wire event_valid,
    input wire signed [15:0] event_value,
    output wire tx,
    output reg [7:0] drop_count
);

    localparam STATE_IDLE = 2'd0;
    localparam STATE_BYTE = 2'd1;
    localparam STATE_WAIT = 2'd2;

    reg [1:0] state;
    reg [1:0] byte_idx;
    reg [15:0] value_r;
    reg tx_start;
    reg [7:0] tx_data;
    wire tx_busy;

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_uart_tx (
        .clk(clk),
        .rst(rst),
        .tx_start(tx_start),
        .tx_data(tx_data),
        .tx_busy(tx_busy),
        .tx(tx)
    );

    always @(posedge clk) begin
        if (rst) begin
            state <= STATE_IDLE;
            byte_idx <= 2'd0;
            value_r <= 16'd0;
            tx_start <= 1'b0;
            tx_data <= 8'd0;
            drop_count <= 8'd0;
        end else begin
            tx_start <= 1'b0;

            case (state)
                STATE_IDLE: begin
                    if (event_valid) begin
                        value_r <= event_value;
                        byte_idx <= 2'd0;
                        state <= STATE_BYTE;
                    end
                end

                STATE_BYTE: begin
                    case (byte_idx)
                        2'd0: tx_data <= 8'hA5;
                        2'd1: tx_data <= value_r[15:8];
                        default: tx_data <= value_r[7:0];
                    endcase
                    tx_start <= 1'b1;
                    state <= STATE_WAIT;
                end

                STATE_WAIT: begin
                    if (event_valid) begin
                        // packet in flight; drop and count
                        drop_count <= drop_count + 1'b1;
                    end
                    if (!tx_start && !tx_busy) begin
                        if (byte_idx == 2'd2) begin
                            state <= STATE_IDLE;
                        end else begin
                            byte_idx <= byte_idx + 1'b1;
                            state <= STATE_BYTE;
                        end
                    end
                end

                default: state <= STATE_IDLE;
            endcase
        end
    end

endmodule
