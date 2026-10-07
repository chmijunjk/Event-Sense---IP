`timescale 1ns / 1ps

// Directed malformed-frame regression for address ranges that leave unused
// binary encodings. N_ROWS=10 and N_COLS=12 make invalid row/column values
// representable with the same four-bit channel data field.
module tb_aer_frame_rx_malformed;

    localparam integer N_ROWS = 10;
    localparam integer N_COLS = 12;
    localparam integer ROW_W  = $clog2(N_ROWS);
    localparam integer COL_W  = $clog2(N_COLS);
    localparam integer DATA_W = (ROW_W > COL_W) ? ROW_W : COL_W;

    localparam [1:0] TAG_ROW_HEAD = 2'b00;
    localparam [1:0] TAG_COL      = 2'b01;
    localparam [1:0] TAG_COL_LAST = 2'b10;
    localparam [1:0] TAG_REPEAT   = 2'b11;

    localparam integer MAX_EXPECTED_EVENTS = 16;
    localparam integer EXPECTED_ERRORS      = 9;
    localparam integer EXPECTED_EVENTS      = 8;
    localparam integer TASK_TIMEOUT_CYCLES  = 200;
    localparam integer GLOBAL_TIMEOUT_CYCLES = 2000;

    reg clk;
    reg rst;

    reg                  in_valid;
    wire                 in_ready;
    reg  [1:0]           in_tag;
    reg  [DATA_W-1:0]    in_data;

    wire                 out_valid;
    reg                  out_ready;
    wire [ROW_W-1:0]     out_row;
    wire [COL_W-1:0]     out_col;
    wire [31:0]          protocol_error_count;

    reg [ROW_W-1:0] expected_rows [0:MAX_EXPECTED_EVENTS-1];
    reg [COL_W-1:0] expected_cols [0:MAX_EXPECTED_EVENTS-1];
    integer expected_write_count;
    integer expected_read_count;
    integer event_count;
    integer expected_errors;

    reg prior_output_stall;
    reg [ROW_W-1:0] stalled_row;
    reg [COL_W-1:0] stalled_col;
    integer output_stall_cycles;

    integer monitor_index;

    aer_frame_rx #(
        .N_ROWS(N_ROWS),
        .N_COLS(N_COLS),
        .ROW_W(ROW_W),
        .COL_W(COL_W),
        .DATA_W(DATA_W)
    ) dut (
        .clk(clk),
        .rst(rst),
        .in_valid(in_valid),
        .in_ready(in_ready),
        .in_tag(in_tag),
        .in_data(in_data),
        .out_valid(out_valid),
        .out_ready(out_ready),
        .out_row(out_row),
        .out_col(out_col),
        .protocol_error_count(protocol_error_count)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task automatic push_expected;
        input integer row_value;
        input integer col_value;
        begin
            if (expected_write_count >= MAX_EXPECTED_EVENTS) begin
                $fatal(1, "Expected-event scoreboard overflow");
            end
            expected_rows[expected_write_count] = row_value;
            expected_cols[expected_write_count] = col_value;
            expected_write_count = expected_write_count + 1;
        end
    endtask

    task automatic drive_word;
        input [1:0] tag_value;
        input [DATA_W-1:0] data_value;
        integer wait_cycles;
        begin
            @(negedge clk);
            in_tag = tag_value;
            in_data = data_value;
            in_valid = 1'b1;

            wait_cycles = 0;
            while (in_ready !== 1'b1) begin
                @(negedge clk);
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > TASK_TIMEOUT_CYCLES) begin
                    $fatal(1,
                           "Timed out driving tag=%b data=%0d",
                           tag_value, data_value);
                end
            end

            @(posedge clk);
            @(negedge clk);
            in_valid = 1'b0;
            in_tag = TAG_ROW_HEAD;
            in_data = {DATA_W{1'b0}};
        end
    endtask

    task automatic drive_valid_word;
        input [1:0] tag_value;
        input [DATA_W-1:0] data_value;
        input integer case_id;
        begin
            drive_word(tag_value, data_value);
            if (protocol_error_count !== expected_errors) begin
                $fatal(1,
                       "Case %0d valid word changed error count: expected %0d, got %0d",
                       case_id, expected_errors, protocol_error_count);
            end
        end
    endtask

    task automatic expect_malformed;
        input [1:0] tag_value;
        input [DATA_W-1:0] data_value;
        input integer case_id;
        integer start_events;
        begin
            start_events = event_count;
            drive_word(tag_value, data_value);
            expected_errors = expected_errors + 1;

            if (protocol_error_count !== expected_errors) begin
                $fatal(1,
                       "Case %0d error increment mismatch: expected %0d, got %0d",
                       case_id, expected_errors, protocol_error_count);
            end

            // With out_ready asserted, any ghost event would be consumed and
            // caught by the scoreboard within this bounded observation window.
            repeat (2) @(negedge clk);
            if ((event_count != start_events) || (out_valid !== 1'b0)) begin
                $fatal(1,
                       "Case %0d malformed word produced a ghost event",
                       case_id);
            end
        end
    endtask

    task automatic wait_for_event_count;
        input integer target_count;
        integer wait_cycles;
        begin
            wait_cycles = 0;
            while (event_count < target_count) begin
                @(negedge clk);
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > TASK_TIMEOUT_CYCLES) begin
                    $fatal(1,
                           "Timed out waiting for %0d events (got %0d)",
                           target_count, event_count);
                end
            end
            if (event_count != target_count) begin
                $fatal(1,
                       "Event count skipped target %0d (got %0d)",
                       target_count, event_count);
            end
        end
    endtask

    task automatic send_valid_single;
        input integer row_value;
        input integer col_value;
        input integer add_output_stall;
        input integer case_id;
        integer target_events;
        begin
            target_events = event_count + 1;
            drive_valid_word(TAG_ROW_HEAD, row_value, case_id);
            push_expected(row_value, col_value);

            if (add_output_stall != 0) begin
                @(negedge clk);
                out_ready = 1'b0;
                drive_valid_word(TAG_COL_LAST, col_value, case_id);

                if ((out_valid !== 1'b1) ||
                    (out_row !== row_value[ROW_W-1:0]) ||
                    (out_col !== col_value[COL_W-1:0]) ||
                    (in_ready !== 1'b0)) begin
                    $fatal(1,
                           "Case %0d failed to establish the directed output stall",
                           case_id);
                end

                repeat (4) @(negedge clk);
                out_ready = 1'b1;
            end else begin
                drive_valid_word(TAG_COL_LAST, col_value, case_id);
            end

            wait_for_event_count(target_events);
            @(negedge clk);
            if (out_valid !== 1'b0) begin
                $fatal(1, "Case %0d valid recovery output did not drain", case_id);
            end
        end
    endtask

    // Output scoreboard and an explicit valid/row/column stall-stability check.
    always @(posedge clk) begin
        if (rst) begin
            expected_read_count <= 0;
            event_count <= 0;
            prior_output_stall <= 1'b0;
            stalled_row <= {ROW_W{1'b0}};
            stalled_col <= {COL_W{1'b0}};
            output_stall_cycles <= 0;
        end else begin
            if (prior_output_stall) begin
                if ((out_valid !== 1'b1) ||
                    (out_row !== stalled_row) ||
                    (out_col !== stalled_col)) begin
                    $fatal(1,
                           "RX output changed while stalled: expected (%0d,%0d), got valid=%b (%0d,%0d)",
                           stalled_row, stalled_col,
                           out_valid, out_row, out_col);
                end
            end

            prior_output_stall <= (out_valid === 1'b1) &&
                                  (out_ready === 1'b0);
            if ((out_valid === 1'b1) && (out_ready === 1'b0)) begin
                stalled_row <= out_row;
                stalled_col <= out_col;
                output_stall_cycles <= output_stall_cycles + 1;
            end

            if ((out_valid === 1'b1) && (out_ready === 1'b1)) begin
                if (expected_read_count >= expected_write_count) begin
                    $fatal(1,
                           "Unexpected ghost event (%0d,%0d)",
                           out_row, out_col);
                end
                if ((out_row !== expected_rows[expected_read_count]) ||
                    (out_col !== expected_cols[expected_read_count])) begin
                    $fatal(1,
                           "Decoded event %0d mismatch: expected (%0d,%0d), got (%0d,%0d)",
                           expected_read_count,
                           expected_rows[expected_read_count],
                           expected_cols[expected_read_count],
                           out_row, out_col);
                end
                expected_read_count <= expected_read_count + 1;
                event_count <= event_count + 1;
            end
        end
    end

    initial begin
        repeat (GLOBAL_TIMEOUT_CYCLES) @(posedge clk);
        $fatal(1, "Global timeout in tb_aer_frame_rx_malformed");
    end

    initial begin
        rst = 1'b1;
        in_valid = 1'b0;
        in_tag = TAG_ROW_HEAD;
        in_data = {DATA_W{1'b0}};
        out_ready = 1'b0;
        expected_write_count = 0;
        expected_errors = 0;
        for (monitor_index = 0;
             monitor_index < MAX_EXPECTED_EVENTS;
             monitor_index = monitor_index + 1) begin
            expected_rows[monitor_index] = {ROW_W{1'b0}};
            expected_cols[monitor_index] = {COL_W{1'b0}};
        end

        repeat (4) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;
        out_ready = 1'b1;
        repeat (2) @(negedge clk);

        if ((protocol_error_count !== 32'd0) ||
            (out_valid !== 1'b0)) begin
            $fatal(1, "Receiver did not reset to a clean idle state");
        end

        // 1) COL without a row context, followed by a valid recovery frame.
        expect_malformed(TAG_COL, 4'd1, 1);
        send_valid_single(0, 0, 0, 101);

        // 2) COL_LAST without a row context must also be rejected and remain
        // idle. The next complete frame must decode normally.
        expect_malformed(TAG_COL_LAST, 4'd2, 2);
        send_valid_single(1, 1, 0, 102);

        // 3) REPEAT is reserved even while idle. Exercise a long output stall
        // on the recovery frame to verify valid/row/column stability.
        expect_malformed(TAG_REPEAT, 4'd0, 3);
        send_valid_single(2, 2, 1, 103);

        // 4) REPEAT in an active frame must abort that frame. A fresh header
        // then establishes a valid recovery frame.
        drive_valid_word(TAG_ROW_HEAD, 4'd3, 4);
        expect_malformed(TAG_REPEAT, 4'd7, 4);
        send_valid_single(4, 3, 0, 104);

        // 5) An invalid ROW_HEAD aborts an already active frame. The following
        // COL_LAST proves the context was cleared before a valid recovery.
        drive_valid_word(TAG_ROW_HEAD, 4'd5, 5);
        expect_malformed(TAG_ROW_HEAD, N_ROWS, 5);
        expect_malformed(TAG_COL_LAST, 4'd1, 6);
        send_valid_single(5, 4, 0, 105);

        // 6) Invalid COL increments the error count but deliberately preserves
        // the active row. A valid COL and COL_LAST must recover within-frame.
        drive_valid_word(TAG_ROW_HEAD, 4'd6, 6);
        expect_malformed(TAG_COL, N_COLS, 7);
        push_expected(6, 4);
        drive_valid_word(TAG_COL, 4'd4, 106);
        push_expected(6, 5);
        drive_valid_word(TAG_COL_LAST, 4'd5, 106);
        wait_for_event_count(expected_write_count);

        // 7) Invalid COL_LAST increments the error count and closes the frame.
        // A second otherwise-valid COL_LAST must fail without a new head.
        drive_valid_word(TAG_ROW_HEAD, 4'd7, 7);
        expect_malformed(TAG_COL_LAST, N_COLS, 8);
        expect_malformed(TAG_COL_LAST, 4'd6, 9);
        send_valid_single(9, 11, 0, 107);

        repeat (3) @(negedge clk);
        if (protocol_error_count !== EXPECTED_ERRORS) begin
            $fatal(1,
                   "Final protocol-error count expected %0d, got %0d",
                   EXPECTED_ERRORS, protocol_error_count);
        end
        if ((event_count != EXPECTED_EVENTS) ||
            (expected_write_count != EXPECTED_EVENTS) ||
            (expected_read_count != expected_write_count)) begin
            $fatal(1,
                   "Final event accounting mismatch: events=%0d written=%0d read=%0d",
                   event_count, expected_write_count, expected_read_count);
        end
        if (out_valid !== 1'b0) begin
            $fatal(1, "Final receiver output did not drain");
        end
        if (output_stall_cycles < 3) begin
            $fatal(1,
                   "Directed output stall was too short: %0d cycles",
                   output_stall_cycles);
        end

        $display("AER_RX_MALFORMED_PASS errors=%0d events=%0d stalls=%0d",
                 protocol_error_count, event_count, output_stall_cycles);
        $finish;
    end

endmodule
