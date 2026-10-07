`timescale 1ns / 1ps

module tb_aer_frame_codec;

    localparam integer N_ROWS = 16;
    localparam integer N_COLS = 16;
    localparam integer ROW_W  = $clog2(N_ROWS);
    localparam integer COL_W  = $clog2(N_COLS);
    localparam integer DATA_W = (ROW_W > COL_W) ? ROW_W : COL_W;
    localparam integer CHANNEL_W = 2 + DATA_W;

    localparam [1:0] TAG_ROW_HEAD = 2'b00;
    localparam [1:0] TAG_COL      = 2'b01;
    localparam [1:0] TAG_COL_LAST = 2'b10;
    localparam [1:0] TAG_REPEAT   = 2'b11;

    localparam integer MAX_EXPECTED      = 128;
    localparam integer BASE_EVENT_COUNT  = 34; // 1 + 2 + 3 + 4 + 8 + 16
    localparam integer BASE_WORD_COUNT   = 40; // sum(k + 1)
    localparam integer TASK_TIMEOUT_CYCLES = 1000;

    reg clk;
    reg rst;

    reg                     tx_in_valid;
    wire                    tx_in_ready;
    reg  [ROW_W-1:0]        tx_in_row;
    reg  [N_COLS-1:0]       tx_in_col_mask;

    wire                    tx_out_valid;
    wire                    tx_out_ready;
    wire [1:0]              tx_out_tag;
    wire [DATA_W-1:0]       tx_out_data;

    reg                     inject_mode;
    reg                     inject_valid;
    reg  [1:0]              inject_tag;
    reg  [DATA_W-1:0]       inject_data;

    wire                    rx_in_valid;
    wire                    rx_in_ready;
    wire [1:0]              rx_in_tag;
    wire [DATA_W-1:0]       rx_in_data;

    wire                    rx_out_valid;
    wire                    rx_out_ready;
    wire [ROW_W-1:0]        rx_out_row;
    wire [COL_W-1:0]        rx_out_col;
    wire [31:0]             protocol_error_count;

    reg                     manual_rx_stall;
    reg  [31:0]             cycle_count;

    reg  [ROW_W-1:0]        expected_rows [0:MAX_EXPECTED-1];
    reg  [COL_W-1:0]        expected_cols [0:MAX_EXPECTED-1];
    integer                 expected_write_count;
    integer                 expected_read_count;
    integer                 rx_event_count;
    integer                 tx_word_count;
    integer                 tx_stall_cycles;

    reg                     prior_tx_stall;
    reg  [1:0]              stalled_tx_tag;
    reg  [DATA_W-1:0]       stalled_tx_data;

    reg                     tx_frame_open;
    reg  [COL_W-1:0]        tx_previous_col;
    integer                 tx_columns_in_frame;

    integer                 base_start_words;
    integer                 base_start_events;
    integer                 base_words;
    integer                 base_events;
    integer                 observed_bits;
    integer                 expected_bits;
    integer                 expected_errors;
    integer                 resync_target;

    aer_frame_tx #(
        .N_ROWS(N_ROWS),
        .N_COLS(N_COLS),
        .ROW_W(ROW_W),
        .COL_W(COL_W),
        .DATA_W(DATA_W)
    ) dut_tx (
        .clk(clk),
        .rst(rst),
        .in_valid(tx_in_valid),
        .in_ready(tx_in_ready),
        .in_row(tx_in_row),
        .in_col_mask(tx_in_col_mask),
        .out_valid(tx_out_valid),
        .out_ready(tx_out_ready),
        .out_tag(tx_out_tag),
        .out_data(tx_out_data)
    );

    aer_frame_rx #(
        .N_ROWS(N_ROWS),
        .N_COLS(N_COLS),
        .ROW_W(ROW_W),
        .COL_W(COL_W),
        .DATA_W(DATA_W)
    ) dut_rx (
        .clk(clk),
        .rst(rst),
        .in_valid(rx_in_valid),
        .in_ready(rx_in_ready),
        .in_tag(rx_in_tag),
        .in_data(rx_in_data),
        .out_valid(rx_out_valid),
        .out_ready(rx_out_ready),
        .out_row(rx_out_row),
        .out_col(rx_out_col),
        .protocol_error_count(protocol_error_count)
    );

    // Normal operation connects the codec directly. Injection mode isolates
    // the transmitter and supplies directed malformed words to the receiver.
    assign rx_in_valid  = inject_mode ? inject_valid : tx_out_valid;
    assign rx_in_tag    = inject_mode ? inject_tag   : tx_out_tag;
    assign rx_in_data   = inject_mode ? inject_data  : tx_out_data;
    assign tx_out_ready = inject_mode ? 1'b0         : rx_in_ready;

    // Deterministic output backpressure: two slots in every eight-cycle
    // pattern are blocked. One round-trip case adds a directed longer stall.
    assign rx_out_ready = !rst && !manual_rx_stall &&
                          (cycle_count[2:0] != 3'd2) &&
                          (cycle_count[2:0] != 3'd5);

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task automatic push_expected;
        input integer row_value;
        input integer col_value;
        begin
            if (expected_write_count >= MAX_EXPECTED) begin
                $fatal(1, "Expected-event storage overflow");
            end
            expected_rows[expected_write_count] = row_value;
            expected_cols[expected_write_count] = col_value;
            expected_write_count = expected_write_count + 1;
        end
    endtask

    task automatic wait_for_event_count;
        input integer target_count;
        integer wait_cycles;
        begin
            wait_cycles = 0;
            while (rx_event_count < target_count) begin
                @(negedge clk);
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > TASK_TIMEOUT_CYCLES) begin
                    $fatal(1,
                           "Timed out waiting for event count %0d (got %0d)",
                           target_count, rx_event_count);
                end
            end
            if (rx_event_count != target_count) begin
                $fatal(1, "Event count skipped target %0d (got %0d)",
                       target_count, rx_event_count);
            end
        end
    endtask

    task automatic wait_for_error_count;
        input integer target_count;
        integer wait_cycles;
        begin
            wait_cycles = 0;
            while (protocol_error_count < target_count) begin
                @(negedge clk);
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > TASK_TIMEOUT_CYCLES) begin
                    $fatal(1,
                           "Timed out waiting for error count %0d (got %0d)",
                           target_count, protocol_error_count);
                end
            end
            if (protocol_error_count != target_count) begin
                $fatal(1, "Protocol error count expected %0d, got %0d",
                       target_count, protocol_error_count);
            end
        end
    endtask

    task automatic wait_for_tx_idle;
        integer wait_cycles;
        begin
            wait_cycles = 0;
            while ((tx_in_ready !== 1'b1) || (tx_out_valid !== 1'b0)) begin
                @(negedge clk);
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > TASK_TIMEOUT_CYCLES) begin
                    $fatal(1, "Timed out waiting for transmitter idle");
                end
            end
        end
    endtask

    task automatic run_round_trip;
        input integer row_value;
        input integer active_columns;
        input integer add_directed_stall;
        reg [N_COLS-1:0] mask_value;
        integer col_index;
        integer start_words;
        integer start_events;
        integer target_events;
        integer wait_cycles;
        integer observed_words_for_case;
        integer bit_per_event_numerator;
        integer expected_bit_numerator;
        begin
            if ((row_value < 0) || (row_value >= N_ROWS)) begin
                $fatal(1, "Invalid row in test case: %0d", row_value);
            end
            if ((active_columns < 1) || (active_columns > N_COLS)) begin
                $fatal(1, "Invalid active-column count: %0d", active_columns);
            end

            wait_for_tx_idle();
            @(negedge clk);

            start_words = tx_word_count;
            start_events = rx_event_count;
            target_events = start_events + active_columns;

            mask_value = {N_COLS{1'b0}};
            for (col_index = 0;
                 col_index < active_columns;
                 col_index = col_index + 1) begin
                mask_value[col_index] = 1'b1;
                push_expected(row_value, col_index);
            end

            tx_in_row = row_value;
            tx_in_col_mask = mask_value;
            tx_in_valid = 1'b1;

            wait_cycles = 0;
            while (tx_in_ready !== 1'b1) begin
                @(negedge clk);
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > TASK_TIMEOUT_CYCLES) begin
                    $fatal(1, "Timed out waiting for TX input ready");
                end
            end

            // The request is accepted on this rising edge. Keep every input
            // field stable until the following falling edge.
            @(posedge clk);
            @(negedge clk);
            tx_in_valid = 1'b0;
            tx_in_row = {ROW_W{1'b0}};
            tx_in_col_mask = {N_COLS{1'b0}};

            if (add_directed_stall != 0) begin
                wait_cycles = 0;
                while (rx_out_valid !== 1'b1) begin
                    @(negedge clk);
                    wait_cycles = wait_cycles + 1;
                    if (wait_cycles > TASK_TIMEOUT_CYCLES) begin
                        $fatal(1, "Timed out waiting to apply directed stall");
                    end
                end
                manual_rx_stall = 1'b1;
                repeat (3) @(negedge clk);
                manual_rx_stall = 1'b0;
            end

            wait_for_event_count(target_events);
            @(negedge clk);

            observed_words_for_case = tx_word_count - start_words;
            if (observed_words_for_case != (active_columns + 1)) begin
                $fatal(1,
                       "k=%0d expected %0d channel words, observed %0d",
                       active_columns, active_columns + 1,
                       observed_words_for_case);
            end

            // bits/event is represented exactly as an integer numerator over
            // active_columns. No rounded real-number comparison is used.
            bit_per_event_numerator = observed_words_for_case * CHANNEL_W;
            expected_bit_numerator = (active_columns + 1) * CHANNEL_W;
            if (bit_per_event_numerator != expected_bit_numerator) begin
                $fatal(1,
                       "k=%0d bit/event numerator expected %0d, got %0d",
                       active_columns, expected_bit_numerator,
                       bit_per_event_numerator);
            end

            $display("ROUND_TRIP row=%0d k=%0d words=%0d bits/event=%0d/%0d",
                     row_value, active_columns, observed_words_for_case,
                     bit_per_event_numerator, active_columns);
        end
    endtask

    task automatic inject_word;
        input [1:0] tag_value;
        input integer data_value;
        integer wait_cycles;
        begin
            if (!inject_mode) begin
                $fatal(1, "inject_word called outside injection mode");
            end

            @(negedge clk);
            inject_tag = tag_value;
            inject_data = data_value;
            inject_valid = 1'b1;

            wait_cycles = 0;
            while (rx_in_ready !== 1'b1) begin
                @(negedge clk);
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > TASK_TIMEOUT_CYCLES) begin
                    $fatal(1, "Timed out injecting tag %b data %0d",
                           tag_value, data_value);
                end
            end

            @(posedge clk);
            @(negedge clk);
            inject_valid = 1'b0;
            inject_tag = TAG_ROW_HEAD;
            inject_data = {DATA_W{1'b0}};
        end
    endtask

    // Scoreboard, protocol grammar checks, and the TX stall-stability check.
    always @(posedge clk) begin
        if (rst) begin
            cycle_count <= 32'd0;
            expected_read_count <= 0;
            rx_event_count <= 0;
            tx_word_count <= 0;
            tx_stall_cycles <= 0;
            prior_tx_stall <= 1'b0;
            stalled_tx_tag <= TAG_ROW_HEAD;
            stalled_tx_data <= {DATA_W{1'b0}};
            tx_frame_open <= 1'b0;
            tx_previous_col <= {COL_W{1'b0}};
            tx_columns_in_frame <= 0;
        end else begin
            cycle_count <= cycle_count + 32'd1;

            if (prior_tx_stall) begin
                if (tx_out_valid !== 1'b1) begin
                    $fatal(1, "TX dropped out_valid while stalled");
                end
                if ((tx_out_tag !== stalled_tx_tag) ||
                    (tx_out_data !== stalled_tx_data)) begin
                    $fatal(1,
                           "TX output changed while stalled: expected %b/%h, got %b/%h",
                           stalled_tx_tag, stalled_tx_data,
                           tx_out_tag, tx_out_data);
                end
            end

            prior_tx_stall <= (tx_out_valid === 1'b1) &&
                              (tx_out_ready === 1'b0);
            if ((tx_out_valid === 1'b1) &&
                (tx_out_ready === 1'b0)) begin
                stalled_tx_tag <= tx_out_tag;
                stalled_tx_data <= tx_out_data;
                tx_stall_cycles <= tx_stall_cycles + 1;
            end

            if ((tx_out_valid === 1'b1) &&
                (tx_out_ready === 1'b1)) begin
                tx_word_count <= tx_word_count + 1;

                if (!tx_frame_open) begin
                    if (tx_out_tag !== TAG_ROW_HEAD) begin
                        $fatal(1, "TX frame did not start with ROW_HEAD");
                    end
                    if (tx_out_data >= N_ROWS) begin
                        $fatal(1, "TX emitted out-of-range row %0d", tx_out_data);
                    end
                    tx_frame_open <= 1'b1;
                    tx_columns_in_frame <= 0;
                end else begin
                    if ((tx_out_tag !== TAG_COL) &&
                        (tx_out_tag !== TAG_COL_LAST)) begin
                        $fatal(1, "TX emitted illegal in-frame tag %b", tx_out_tag);
                    end
                    if (tx_out_data >= N_COLS) begin
                        $fatal(1, "TX emitted out-of-range column %0d", tx_out_data);
                    end
                    if ((tx_columns_in_frame > 0) &&
                        (tx_out_data[COL_W-1:0] <= tx_previous_col)) begin
                        $fatal(1,
                               "TX columns not ascending: previous %0d, current %0d",
                               tx_previous_col, tx_out_data[COL_W-1:0]);
                    end

                    tx_previous_col <= tx_out_data[COL_W-1:0];
                    tx_columns_in_frame <= tx_columns_in_frame + 1;
                    if (tx_out_tag === TAG_COL_LAST) begin
                        tx_frame_open <= 1'b0;
                    end
                end
            end

            if ((rx_out_valid === 1'b1) &&
                (rx_out_ready === 1'b1)) begin
                if (expected_read_count >= expected_write_count) begin
                    $fatal(1,
                           "Unexpected decoded event row=%0d col=%0d",
                           rx_out_row, rx_out_col);
                end
                if ((rx_out_row !== expected_rows[expected_read_count]) ||
                    (rx_out_col !== expected_cols[expected_read_count])) begin
                    $fatal(1,
                           "Decoded event %0d mismatch: expected (%0d,%0d), got (%0d,%0d)",
                           expected_read_count,
                           expected_rows[expected_read_count],
                           expected_cols[expected_read_count],
                           rx_out_row, rx_out_col);
                end
                expected_read_count <= expected_read_count + 1;
                rx_event_count <= rx_event_count + 1;
            end
        end
    end

    // Independent global watchdog in addition to bounded task waits.
    initial begin
        repeat (5000) @(posedge clk);
        $fatal(1, "Global timeout in tb_aer_frame_codec");
    end

    initial begin
        rst = 1'b1;
        tx_in_valid = 1'b0;
        tx_in_row = {ROW_W{1'b0}};
        tx_in_col_mask = {N_COLS{1'b0}};
        inject_mode = 1'b0;
        inject_valid = 1'b0;
        inject_tag = TAG_ROW_HEAD;
        inject_data = {DATA_W{1'b0}};
        manual_rx_stall = 1'b0;
        expected_write_count = 0;

        repeat (4) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;
        repeat (2) @(negedge clk);

        if (protocol_error_count !== 32'd0) begin
            $fatal(1, "Protocol error counter did not reset");
        end

        base_start_words = tx_word_count;
        base_start_events = rx_event_count;

        // One row per frame; the lowest k columns are active.
        run_round_trip(1,  1, 0);
        run_round_trip(2,  2, 0);
        run_round_trip(3,  3, 0);
        run_round_trip(4,  4, 1); // guaranteed multi-cycle output stall
        run_round_trip(5,  8, 0);
        run_round_trip(6, 16, 0);

        base_words = tx_word_count - base_start_words;
        base_events = rx_event_count - base_start_events;
        if ((base_words != BASE_WORD_COUNT) ||
            (base_events != BASE_EVENT_COUNT)) begin
            $fatal(1,
                   "Aggregate codec count mismatch: words %0d/%0d, events %0d/%0d",
                   base_words, BASE_WORD_COUNT,
                   base_events, BASE_EVENT_COUNT);
        end

        // Verify the aggregate bit/event ratio by exact cross multiplication:
        // observed_bits/base_events == expected_bits/BASE_EVENT_COUNT.
        observed_bits = base_words * CHANNEL_W;
        expected_bits = BASE_WORD_COUNT * CHANNEL_W;
        if ((observed_bits * BASE_EVENT_COUNT) !=
            (expected_bits * base_events)) begin
            $fatal(1,
                   "Aggregate bit/event mismatch: observed %0d/%0d expected %0d/%0d",
                   observed_bits, base_events,
                   expected_bits, BASE_EVENT_COUNT);
        end
        $display("AGGREGATE words=%0d events=%0d bits/event=%0d/%0d",
                 base_words, base_events, observed_bits, base_events);

        if (protocol_error_count !== 32'd0) begin
            $fatal(1, "Valid round trips raised %0d protocol errors",
                   protocol_error_count);
        end

        wait_for_tx_idle();
        @(negedge clk);
        inject_mode = 1'b1;
        expected_errors = 0;

        // 1) A column without a preceding head is malformed.
        inject_word(TAG_COL, 1);
        expected_errors = expected_errors + 1;
        wait_for_error_count(expected_errors);

        // 2) A second ROW_HEAD before COL_LAST is malformed, but the valid
        // second head is also a resynchronization point. Close that new frame
        // and verify that its address is decoded.
        inject_word(TAG_ROW_HEAD, 7);
        if (protocol_error_count != expected_errors) begin
            $fatal(1, "Initial ROW_HEAD unexpectedly raised an error");
        end
        inject_word(TAG_ROW_HEAD, 8);
        expected_errors = expected_errors + 1;
        wait_for_error_count(expected_errors);

        resync_target = rx_event_count + 1;
        push_expected(8, 3);
        inject_word(TAG_COL_LAST, 3);
        wait_for_event_count(resync_target);
        if (protocol_error_count != expected_errors) begin
            $fatal(1, "Resynchronized COL_LAST unexpectedly raised an error");
        end

        // 3) REPEAT is reserved in this MVP. Inject it in an active frame and
        // require one error and an abort back to the idle parser state.
        inject_word(TAG_ROW_HEAD, 9);
        inject_word(TAG_REPEAT, 2);
        expected_errors = expected_errors + 1;
        wait_for_error_count(expected_errors);

        // Return to the real TX/RX connection and prove post-error recovery.
        @(negedge clk);
        inject_mode = 1'b0;
        run_round_trip(10, 4, 0);

        if (protocol_error_count != expected_errors) begin
            $fatal(1,
                   "Recovery frame changed error count: expected %0d, got %0d",
                   expected_errors, protocol_error_count);
        end
        if (expected_errors != 3) begin
            $fatal(1, "Internal test error: expected exactly three injections");
        end

        wait_for_tx_idle();
        @(negedge clk);
        if (tx_frame_open) begin
            $fatal(1, "TX grammar monitor ended inside a frame");
        end
        if (expected_read_count != expected_write_count) begin
            $fatal(1, "Scoreboard not empty: consumed %0d of %0d events",
                   expected_read_count, expected_write_count);
        end
        if (tx_stall_cycles == 0) begin
            $fatal(1, "No transmitter stall was observed");
        end

        $display("AER_CODEC_TEST_PASS events=%0d words=%0d stalls=%0d errors=%0d",
                 rx_event_count, tx_word_count,
                 tx_stall_cycles, protocol_error_count);
        $finish;
    end

endmodule
