`timescale 1ns / 1ps

module tb_aer_integrated_compare;

    localparam integer N_ROWS   = 16;
    localparam integer N_COLS   = 16;
    localparam integer ROW_W    = $clog2(N_ROWS);
    localparam integer COL_W    = $clog2(N_COLS);
    localparam integer ADDR_W   = ROW_W + COL_W;
    localparam integer DATA_W   = (ROW_W > COL_W) ? ROW_W : COL_W;
    localparam integer N_REQ    = N_ROWS * N_COLS;
    localparam integer V2_WORD_W = 2 + DATA_W;

    localparam integer MAX_EVENTS  = 4096;
    localparam integer MAX_BATCHES = 1024;
    localparam integer WAIT_LIMIT  = 20000;

    localparam [1:0] TAG_ROW_HEAD = 2'b00;
    localparam [1:0] TAG_COL      = 2'b01;
    localparam [1:0] TAG_COL_LAST = 2'b10;

    reg clk;
    reg rst;

    reg  [N_REQ-1:0] req_v1;
    wire [N_REQ-1:0] req_ack_v1;
    wire             aer_valid_v1;
    wire             aer_ready_v1;
    wire [ADDR_W-1:0] aer_addr_v1;

    reg  [N_REQ-1:0] req_v2;
    wire [N_REQ-1:0] req_ack_v2;
    wire             aer_valid_v2;
    wire             aer_ready_v2;
    wire [1:0]       aer_tag_v2;
    wire [DATA_W-1:0] aer_data_v2;

    wire             rx_in_valid;
    wire             rx_in_ready;
    wire             rx_out_valid;
    wire             rx_out_ready;
    wire [ROW_W-1:0] rx_out_row;
    wire [COL_W-1:0] rx_out_col;
    wire [31:0]      protocol_error_count;

    integer cycle_count;
    reg pattern_enable;
    reg manual_v1_ready;
    reg manual_v2_word_ready;
    reg manual_rx_ready;

    wire v2_word_gate;
    assign aer_ready_v1 = pattern_enable ?
        ((cycle_count % 4) != 1) : manual_v1_ready;
    assign v2_word_gate = pattern_enable ?
        ((cycle_count % 5) != 2) : manual_v2_word_ready;
    assign rx_out_ready = pattern_enable ?
        ((cycle_count % 6) != 3) : manual_rx_ready;

    // Gate both directions of the internal V2 channel handshake. When the
    // word gate is closed, TX sees not-ready and RX sees not-valid.
    assign aer_ready_v2 = v2_word_gate && rx_in_ready;
    assign rx_in_valid  = v2_word_gate && aer_valid_v2;

    aer_v1_row_top #(
        .N_ROWS(N_ROWS),
        .N_COLS(N_COLS)
    ) dut_v1 (
        .clk(clk),
        .rst(rst),
        .req(req_v1),
        .req_ack(req_ack_v1),
        .aer_valid(aer_valid_v1),
        .aer_ready(aer_ready_v1),
        .aer_addr(aer_addr_v1)
    );

    aer_v2_top #(
        .N_ROWS(N_ROWS),
        .N_COLS(N_COLS)
    ) dut_v2 (
        .clk(clk),
        .rst(rst),
        .req(req_v2),
        .req_ack(req_ack_v2),
        .aer_valid(aer_valid_v2),
        .aer_ready(aer_ready_v2),
        .aer_tag(aer_tag_v2),
        .aer_data(aer_data_v2)
    );

    aer_frame_rx #(
        .N_ROWS(N_ROWS),
        .N_COLS(N_COLS),
        .ROW_W(ROW_W),
        .COL_W(COL_W),
        .DATA_W(DATA_W)
    ) u_frame_rx (
        .clk(clk),
        .rst(rst),
        .in_valid(rx_in_valid),
        .in_ready(rx_in_ready),
        .in_tag(aer_tag_v2),
        .in_data(aer_data_v2),
        .out_valid(rx_out_valid),
        .out_ready(rx_out_ready),
        .out_row(rx_out_row),
        .out_col(rx_out_col),
        .protocol_error_count(protocol_error_count)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Update the deterministic ready pattern on the falling edge so every
    // ready signal is stable for the complete setup/hold window around the
    // DUT's rising edge. This avoids simulator-dependent active-region races.
    always @(negedge clk) begin
        if (rst) begin
            cycle_count <= 0;
        end else begin
            cycle_count <= cycle_count + 1;
        end
    end

    reg [ADDR_W-1:0] expected_v1 [0:MAX_EVENTS-1];
    reg [ADDR_W-1:0] expected_v2 [0:MAX_EVENTS-1];
    integer expected_v1_write;
    integer expected_v1_read;
    integer expected_v2_write;
    integer expected_v2_read;

    integer ack_rows_v1 [0:MAX_BATCHES-1];
    integer ack_rows_v2 [0:MAX_BATCHES-1];
    integer ack_rows_v1_count;
    integer ack_rows_v2_count;

    integer v1_batch_count;
    integer v2_batch_count;
    integer v1_accepted_events;
    integer v2_accepted_events;
    integer v1_emitted_events;
    integer v2_emitted_events;
    integer v1_channel_words;
    integer v2_channel_words;

    integer lifetime_v1_stalls;
    integer lifetime_v2_word_stalls;
    integer lifetime_rx_stalls;

    reg prior_v1_stall;
    reg prior_v2_word_stall;
    reg prior_rx_stall;
    reg [ADDR_W-1:0] stalled_v1_addr;
    reg [1:0] stalled_v2_tag;
    reg [DATA_W-1:0] stalled_v2_data;
    reg [ROW_W-1:0] stalled_rx_row;
    reg [COL_W-1:0] stalled_rx_col;

    reg v2_frame_open;
    reg [COL_W-1:0] v2_previous_col;
    integer v2_columns_in_frame;

    integer monitor_index;
    integer ack_count_tmp;
    integer ack_row_tmp;
    integer observed_addr_tmp;

    integer aggregate_v1_words;
    integer aggregate_v2_words;
    integer aggregate_v1_bits;
    integer aggregate_v2_bits;
    integer measured_cases;

    function automatic [N_COLS-1:0] low_k_mask;
        input integer k;
        integer bit_index;
        begin
            low_k_mask = {N_COLS{1'b0}};
            for (bit_index = 0; bit_index < N_COLS; bit_index = bit_index + 1) begin
                if (bit_index < k) begin
                    low_k_mask[bit_index] = 1'b1;
                end
            end
        end
    endfunction

    function automatic integer mask_popcount;
        input [N_COLS-1:0] mask;
        integer bit_index;
        begin
            mask_popcount = 0;
            for (bit_index = 0; bit_index < N_COLS; bit_index = bit_index + 1) begin
                if (mask[bit_index]) begin
                    mask_popcount = mask_popcount + 1;
                end
            end
        end
    endfunction

    function automatic [N_REQ-1:0] row_request;
        input integer row_value;
        input [N_COLS-1:0] mask_value;
        integer col_value;
        begin
            row_request = {N_REQ{1'b0}};
            for (col_value = 0; col_value < N_COLS; col_value = col_value + 1) begin
                row_request[row_value*N_COLS + col_value] = mask_value[col_value];
            end
        end
    endfunction

    task automatic apply_reset;
        begin
            @(negedge clk);
            pattern_enable = 1'b0;
            manual_v1_ready = 1'b1;
            manual_v2_word_ready = 1'b1;
            manual_rx_ready = 1'b1;
            req_v1 = {N_REQ{1'b0}};
            req_v2 = {N_REQ{1'b0}};
            rst = 1'b1;
            repeat (3) @(posedge clk);
            @(negedge clk);
            rst = 1'b0;
            @(negedge clk);
        end
    endtask

    task automatic wait_for_case_drain;
        input integer target_v1_events;
        input integer target_v2_events;
        integer wait_cycles;
        begin
            wait_cycles = 0;
            while ((v1_emitted_events < target_v1_events) ||
                   (v2_emitted_events < target_v2_events)) begin
                @(negedge clk);
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > WAIT_LIMIT) begin
                    $fatal(1,
                           "Timeout draining case: V1 %0d/%0d V2 %0d/%0d",
                           v1_emitted_events, target_v1_events,
                           v2_emitted_events, target_v2_events);
                end
            end

            if ((expected_v1_read != expected_v1_write) ||
                (expected_v2_read != expected_v2_write)) begin
                $fatal(1,
                       "Accepted-event scoreboard did not drain: V1 %0d/%0d V2 %0d/%0d",
                       expected_v1_read, expected_v1_write,
                       expected_v2_read, expected_v2_write);
            end
        end
    endtask

    task automatic run_mask_case;
        input integer row_value;
        input [N_COLS-1:0] mask_value;
        input integer expected_k;
        input integer report_k;

        integer start_v1_batches;
        integer start_v2_batches;
        integer start_v1_accepted;
        integer start_v2_accepted;
        integer start_v1_emitted;
        integer start_v2_emitted;
        integer start_v1_words;
        integer start_v2_words;
        integer delta_v1_words;
        integer delta_v2_words;
        integer wait_cycles_v1;
        integer wait_cycles_v2;
        reg [N_REQ-1:0] request_value;
        begin
            if (mask_popcount(mask_value) != expected_k) begin
                $fatal(1, "Internal case error: mask %h has %0d bits, expected %0d",
                       mask_value, mask_popcount(mask_value), expected_k);
            end

            start_v1_batches  = v1_batch_count;
            start_v2_batches  = v2_batch_count;
            start_v1_accepted = v1_accepted_events;
            start_v2_accepted = v2_accepted_events;
            start_v1_emitted  = v1_emitted_events;
            start_v2_emitted  = v2_emitted_events;
            start_v1_words    = v1_channel_words;
            start_v2_words    = v2_channel_words;
            request_value     = row_request(row_value, mask_value);

            @(negedge clk);
            req_v1 = request_value;
            req_v2 = request_value;

            // The two channels have different frame lengths. Clear each
            // source replica immediately after its own batch acknowledgement.
            fork
                begin : wait_and_clear_v1
                    wait_cycles_v1 = 0;
                    while (v1_batch_count < (start_v1_batches + 1)) begin
                        @(negedge clk);
                        wait_cycles_v1 = wait_cycles_v1 + 1;
                        if (wait_cycles_v1 > WAIT_LIMIT) begin
                            $fatal(1, "Timeout waiting for V1 batch acknowledgement");
                        end
                    end
                    req_v1 = {N_REQ{1'b0}};
                end
                begin : wait_and_clear_v2
                    wait_cycles_v2 = 0;
                    while (v2_batch_count < (start_v2_batches + 1)) begin
                        @(negedge clk);
                        wait_cycles_v2 = wait_cycles_v2 + 1;
                        if (wait_cycles_v2 > WAIT_LIMIT) begin
                            $fatal(1, "Timeout waiting for V2 batch acknowledgement");
                        end
                    end
                    req_v2 = {N_REQ{1'b0}};
                end
            join

            wait_for_case_drain(start_v1_emitted + expected_k,
                                start_v2_emitted + expected_k);

            if ((v1_batch_count - start_v1_batches) != 1 ||
                (v2_batch_count - start_v2_batches) != 1) begin
                $fatal(1, "Case generated extra batches: V1=%0d V2=%0d",
                       v1_batch_count - start_v1_batches,
                       v2_batch_count - start_v2_batches);
            end
            if ((v1_accepted_events - start_v1_accepted) != expected_k ||
                (v2_accepted_events - start_v2_accepted) != expected_k) begin
                $fatal(1, "Case accepted-event mismatch for k=%0d: V1=%0d V2=%0d",
                       expected_k,
                       v1_accepted_events - start_v1_accepted,
                       v2_accepted_events - start_v2_accepted);
            end

            delta_v1_words = v1_channel_words - start_v1_words;
            delta_v2_words = v2_channel_words - start_v2_words;
            if (delta_v1_words != expected_k) begin
                $fatal(1, "V1 word count for k=%0d expected %0d, got %0d",
                       expected_k, expected_k, delta_v1_words);
            end
            if (delta_v2_words != (expected_k + 1)) begin
                $fatal(1, "V2 word count for k=%0d expected %0d, got %0d",
                       expected_k, expected_k + 1, delta_v2_words);
            end

            if (report_k != 0) begin
                aggregate_v1_words = aggregate_v1_words + delta_v1_words;
                aggregate_v2_words = aggregate_v2_words + delta_v2_words;
                aggregate_v1_bits = aggregate_v1_bits + delta_v1_words*ADDR_W;
                aggregate_v2_bits = aggregate_v2_bits + delta_v2_words*V2_WORD_W;
                measured_cases = measured_cases + 1;
                $display("K_RESULT k=%0d v1_words=%0d v1_payload_bits=%0d v2_words=%0d v2_payload_bits=%0d",
                         expected_k,
                         delta_v1_words, delta_v1_words*ADDR_W,
                         delta_v2_words, delta_v2_words*V2_WORD_W);
            end
        end
    endtask

    // Main data-integrity monitor. Accepted multi-hot masks are expanded in
    // ascending flat-address order and later consumed by each output path.
    always @(posedge clk) begin
        if (rst) begin
            expected_v1_write = 0;
            expected_v1_read = 0;
            expected_v2_write = 0;
            expected_v2_read = 0;
            ack_rows_v1_count = 0;
            ack_rows_v2_count = 0;
            v1_batch_count = 0;
            v2_batch_count = 0;
            v1_accepted_events = 0;
            v2_accepted_events = 0;
            v1_emitted_events = 0;
            v2_emitted_events = 0;
            v1_channel_words = 0;
            v2_channel_words = 0;
            prior_v1_stall = 1'b0;
            prior_v2_word_stall = 1'b0;
            prior_rx_stall = 1'b0;
            stalled_v1_addr = {ADDR_W{1'b0}};
            stalled_v2_tag = TAG_ROW_HEAD;
            stalled_v2_data = {DATA_W{1'b0}};
            stalled_rx_row = {ROW_W{1'b0}};
            stalled_rx_col = {COL_W{1'b0}};
            v2_frame_open = 1'b0;
            v2_previous_col = {COL_W{1'b0}};
            v2_columns_in_frame = 0;
        end else begin
            if (prior_v1_stall) begin
                if ((aer_valid_v1 !== 1'b1) ||
                    (aer_addr_v1 !== stalled_v1_addr)) begin
                    $fatal(1, "V1 output changed while stalled");
                end
            end
            if (prior_v2_word_stall) begin
                if ((aer_valid_v2 !== 1'b1) ||
                    (aer_tag_v2 !== stalled_v2_tag) ||
                    (aer_data_v2 !== stalled_v2_data)) begin
                    $fatal(1, "V2 word changed while stalled");
                end
            end
            if (prior_rx_stall) begin
                if ((rx_out_valid !== 1'b1) ||
                    (rx_out_row !== stalled_rx_row) ||
                    (rx_out_col !== stalled_rx_col)) begin
                    $fatal(1, "V2 RX event changed while stalled");
                end
            end

            prior_v1_stall = (aer_valid_v1 === 1'b1) &&
                             (aer_ready_v1 === 1'b0);
            prior_v2_word_stall = (aer_valid_v2 === 1'b1) &&
                                  (aer_ready_v2 === 1'b0);
            prior_rx_stall = (rx_out_valid === 1'b1) &&
                             (rx_out_ready === 1'b0);

            if (prior_v1_stall) begin
                stalled_v1_addr = aer_addr_v1;
                lifetime_v1_stalls = lifetime_v1_stalls + 1;
            end
            if (prior_v2_word_stall) begin
                stalled_v2_tag = aer_tag_v2;
                stalled_v2_data = aer_data_v2;
                lifetime_v2_word_stalls = lifetime_v2_word_stalls + 1;
            end
            if (prior_rx_stall) begin
                stalled_rx_row = rx_out_row;
                stalled_rx_col = rx_out_col;
                lifetime_rx_stalls = lifetime_rx_stalls + 1;
            end

            // V1: one flat word is one emitted event.
            if ((aer_valid_v1 === 1'b1) && (aer_ready_v1 === 1'b1)) begin
                if (expected_v1_read >= expected_v1_write) begin
                    $fatal(1, "V1 ghost output address %0d", aer_addr_v1);
                end
                if (aer_addr_v1 !== expected_v1[expected_v1_read]) begin
                    $fatal(1, "V1 output mismatch: expected %0d, got %0d",
                           expected_v1[expected_v1_read], aer_addr_v1);
                end
                expected_v1_read = expected_v1_read + 1;
                v1_emitted_events = v1_emitted_events + 1;
                v1_channel_words = v1_channel_words + 1;
            end

            // Count and validate every transmitted V2 channel word.
            if ((aer_valid_v2 === 1'b1) && (aer_ready_v2 === 1'b1)) begin
                v2_channel_words = v2_channel_words + 1;
                if (!v2_frame_open) begin
                    if (aer_tag_v2 !== TAG_ROW_HEAD) begin
                        $fatal(1, "V2 frame did not start with ROW_HEAD");
                    end
                    if (aer_data_v2 >= N_ROWS) begin
                        $fatal(1, "V2 emitted invalid row %0d", aer_data_v2);
                    end
                    v2_frame_open = 1'b1;
                    v2_columns_in_frame = 0;
                end else begin
                    if ((aer_tag_v2 !== TAG_COL) &&
                        (aer_tag_v2 !== TAG_COL_LAST)) begin
                        $fatal(1, "V2 emitted illegal in-frame tag %b", aer_tag_v2);
                    end
                    if (aer_data_v2 >= N_COLS) begin
                        $fatal(1, "V2 emitted invalid column %0d", aer_data_v2);
                    end
                    if ((v2_columns_in_frame > 0) &&
                        (aer_data_v2[COL_W-1:0] <= v2_previous_col)) begin
                        $fatal(1, "V2 columns not ascending: previous %0d current %0d",
                               v2_previous_col, aer_data_v2[COL_W-1:0]);
                    end
                    v2_previous_col = aer_data_v2[COL_W-1:0];
                    v2_columns_in_frame = v2_columns_in_frame + 1;
                    if (aer_tag_v2 === TAG_COL_LAST) begin
                        v2_frame_open = 1'b0;
                    end
                end
            end

            // V2 events are checked only after complete frame decoding.
            if ((rx_out_valid === 1'b1) && (rx_out_ready === 1'b1)) begin
                if (expected_v2_read >= expected_v2_write) begin
                    $fatal(1, "V2 ghost decoded event row=%0d col=%0d",
                           rx_out_row, rx_out_col);
                end
                observed_addr_tmp = {rx_out_row, rx_out_col};
                if (observed_addr_tmp[ADDR_W-1:0] !==
                    expected_v2[expected_v2_read]) begin
                    $fatal(1, "V2 decoded mismatch: expected %0d, got %0d",
                           expected_v2[expected_v2_read], observed_addr_tmp);
                end
                expected_v2_read = expected_v2_read + 1;
                v2_emitted_events = v2_emitted_events + 1;
            end

            if (^req_ack_v1 === 1'bx) begin
                $fatal(1, "V1 req_ack contains X/Z");
            end
            if (^req_ack_v2 === 1'bx) begin
                $fatal(1, "V2 req_ack contains X/Z");
            end

            if (req_ack_v1 != {N_REQ{1'b0}}) begin
                if ((req_ack_v1 & ~req_v1) !== {N_REQ{1'b0}}) begin
                    $fatal(1, "V1 acknowledged a non-requested event");
                end
                ack_count_tmp = 0;
                ack_row_tmp = -1;
                for (monitor_index = 0;
                     monitor_index < N_REQ;
                     monitor_index = monitor_index + 1) begin
                    if (req_ack_v1[monitor_index]) begin
                        if (ack_row_tmp < 0) begin
                            ack_row_tmp = monitor_index / N_COLS;
                        end else if (ack_row_tmp != (monitor_index / N_COLS)) begin
                            $fatal(1, "V1 req_ack spans multiple rows");
                        end
                        if (expected_v1_write >= MAX_EVENTS) begin
                            $fatal(1, "V1 expected-event queue overflow");
                        end
                        expected_v1[expected_v1_write] = monitor_index;
                        expected_v1_write = expected_v1_write + 1;
                        ack_count_tmp = ack_count_tmp + 1;
                    end
                end
                if (ack_count_tmp == 0) begin
                    $fatal(1, "V1 nonzero acknowledgement decoded as empty");
                end
                if (ack_rows_v1_count >= MAX_BATCHES) begin
                    $fatal(1, "V1 batch-row history overflow");
                end
                ack_rows_v1[ack_rows_v1_count] = ack_row_tmp;
                ack_rows_v1_count = ack_rows_v1_count + 1;
                v1_batch_count = v1_batch_count + 1;
                v1_accepted_events = v1_accepted_events + ack_count_tmp;
            end

            if (req_ack_v2 != {N_REQ{1'b0}}) begin
                if ((req_ack_v2 & ~req_v2) !== {N_REQ{1'b0}}) begin
                    $fatal(1, "V2 acknowledged a non-requested event");
                end
                ack_count_tmp = 0;
                ack_row_tmp = -1;
                for (monitor_index = 0;
                     monitor_index < N_REQ;
                     monitor_index = monitor_index + 1) begin
                    if (req_ack_v2[monitor_index]) begin
                        if (ack_row_tmp < 0) begin
                            ack_row_tmp = monitor_index / N_COLS;
                        end else if (ack_row_tmp != (monitor_index / N_COLS)) begin
                            $fatal(1, "V2 req_ack spans multiple rows");
                        end
                        if (expected_v2_write >= MAX_EVENTS) begin
                            $fatal(1, "V2 expected-event queue overflow");
                        end
                        expected_v2[expected_v2_write] = monitor_index;
                        expected_v2_write = expected_v2_write + 1;
                        ack_count_tmp = ack_count_tmp + 1;
                    end
                end
                if (ack_count_tmp == 0) begin
                    $fatal(1, "V2 nonzero acknowledgement decoded as empty");
                end
                if (ack_rows_v2_count >= MAX_BATCHES) begin
                    $fatal(1, "V2 batch-row history overflow");
                end
                ack_rows_v2[ack_rows_v2_count] = ack_row_tmp;
                ack_rows_v2_count = ack_rows_v2_count + 1;
                v2_batch_count = v2_batch_count + 1;
                v2_accepted_events = v2_accepted_events + ack_count_tmp;
            end
        end
    end

    // Independent watchdog catches protocol deadlock as well as task bugs.
    initial begin
        repeat (200000) @(posedge clk);
        $fatal(1, "Global timeout in tb_aer_integrated_compare");
    end

    integer fairness_index;
    integer fairness_expected_row;
    integer fairness_wait_v1;
    integer fairness_wait_v2;
    integer reset_start_v1_batches;
    integer reset_start_v2_batches;
    integer reset_wait_v1;
    integer reset_wait_v2;
    reg [N_REQ-1:0] fairness_request;
    reg [N_REQ-1:0] reset_request;

    initial begin
        rst = 1'b1;
        req_v1 = {N_REQ{1'b0}};
        req_v2 = {N_REQ{1'b0}};
        pattern_enable = 1'b0;
        manual_v1_ready = 1'b1;
        manual_v2_word_ready = 1'b1;
        manual_rx_ready = 1'b1;
        cycle_count = 0;
        lifetime_v1_stalls = 0;
        lifetime_v2_word_stalls = 0;
        lifetime_rx_stalls = 0;
        aggregate_v1_words = 0;
        aggregate_v2_words = 0;
        aggregate_v1_bits = 0;
        aggregate_v2_bits = 0;
        measured_cases = 0;

        repeat (4) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;
        pattern_enable = 1'b1;
        @(negedge clk);

        // Protocol-efficiency sweep. Each case is one accepted row batch.
        run_mask_case(1, low_k_mask(1),  1, 1);
        run_mask_case(2, low_k_mask(2),  2, 1);
        run_mask_case(3, low_k_mask(3),  3, 1);
        run_mask_case(4, low_k_mask(4),  4, 1);
        run_mask_case(5, low_k_mask(8),  8, 1);
        run_mask_case(6, low_k_mask(16), 16, 1);

        if ((measured_cases != 6) ||
            (aggregate_v1_words != 34) ||
            (aggregate_v2_words != 40) ||
            (aggregate_v1_bits != 272) ||
            (aggregate_v2_bits != 240)) begin
            $fatal(1,
                   "Aggregate mismatch: cases=%0d V1=%0d/%0d bits V2=%0d/%0d bits",
                   measured_cases,
                   aggregate_v1_words, aggregate_v1_bits,
                   aggregate_v2_words, aggregate_v2_bits);
        end
        $display("AGGREGATE_RESULT events=34 v1_words=%0d v1_payload_bits=%0d v2_words=%0d v2_payload_bits=%0d",
                 aggregate_v1_words, aggregate_v1_bits,
                 aggregate_v2_words, aggregate_v2_bits);

        // Sparse masks prove that neither serializer assumes contiguous lows.
        run_mask_case(7, 16'h8000, 1, 0);
        run_mask_case(8, 16'h8421, 4, 0);
        run_mask_case(9, 16'hA55A, 8, 0);
        $display("SPARSE_MASKS_PASS high=8000 sparse1=8421 sparse2=A55A");

        // Four continuously replenished rows must be serviced in circular
        // order twice, including the row 15 -> row 0 wrap.
        apply_reset();
        pattern_enable = 1'b1;
        fairness_request = {N_REQ{1'b0}};
        fairness_request[0*N_COLS + 0] = 1'b1;
        fairness_request[4*N_COLS + 1] = 1'b1;
        fairness_request[8*N_COLS + 2] = 1'b1;
        fairness_request[15*N_COLS + 3] = 1'b1;
        @(negedge clk);
        req_v1 = fairness_request;
        req_v2 = fairness_request;

        fork
            begin : fairness_v1_source
                fairness_wait_v1 = 0;
                while (v1_batch_count < 8) begin
                    @(negedge clk);
                    fairness_wait_v1 = fairness_wait_v1 + 1;
                    if (fairness_wait_v1 > WAIT_LIMIT) begin
                        $fatal(1, "Timeout in V1 row-RR test");
                    end
                end
                req_v1 = {N_REQ{1'b0}};
            end
            begin : fairness_v2_source
                fairness_wait_v2 = 0;
                while (v2_batch_count < 8) begin
                    @(negedge clk);
                    fairness_wait_v2 = fairness_wait_v2 + 1;
                    if (fairness_wait_v2 > WAIT_LIMIT) begin
                        $fatal(1, "Timeout in V2 row-RR test");
                    end
                end
                req_v2 = {N_REQ{1'b0}};
            end
        join

        wait_for_case_drain(8, 8);
        if ((ack_rows_v1_count != 8) || (ack_rows_v2_count != 8)) begin
            $fatal(1, "Unexpected row-RR batch counts: V1=%0d V2=%0d",
                   ack_rows_v1_count, ack_rows_v2_count);
        end
        for (fairness_index = 0; fairness_index < 8;
             fairness_index = fairness_index + 1) begin
            case (fairness_index % 4)
                0: fairness_expected_row = 0;
                1: fairness_expected_row = 4;
                2: fairness_expected_row = 8;
                default: fairness_expected_row = 15;
            endcase
            if ((ack_rows_v1[fairness_index] != fairness_expected_row) ||
                (ack_rows_v2[fairness_index] != fairness_expected_row)) begin
                $fatal(1,
                       "Row-RR sequence %0d expected row %0d, got V1=%0d V2=%0d",
                       fairness_index, fairness_expected_row,
                       ack_rows_v1[fairness_index],
                       ack_rows_v2[fairness_index]);
            end
        end
        $display("ROW_RR_PASS sequence=0,4,8,15,0,4,8,15");

        // Accept a dense batch, transfer a few words, then reset while both
        // serializers still contain accepted but un-emitted events.
        apply_reset();
        pattern_enable = 1'b0;
        manual_v1_ready = 1'b1;
        manual_v2_word_ready = 1'b1;
        manual_rx_ready = 1'b1;
        reset_start_v1_batches = v1_batch_count;
        reset_start_v2_batches = v2_batch_count;
        reset_request = row_request(6, 16'hFFFF);
        @(negedge clk);
        req_v1 = reset_request;
        req_v2 = reset_request;

        fork
            begin : reset_wait_v1_ack
                reset_wait_v1 = 0;
                while (v1_batch_count < (reset_start_v1_batches + 1)) begin
                    @(negedge clk);
                    reset_wait_v1 = reset_wait_v1 + 1;
                    if (reset_wait_v1 > WAIT_LIMIT) begin
                        $fatal(1, "Timeout waiting for V1 reset-test batch");
                    end
                end
                req_v1 = {N_REQ{1'b0}};
            end
            begin : reset_wait_v2_ack
                reset_wait_v2 = 0;
                while (v2_batch_count < (reset_start_v2_batches + 1)) begin
                    @(negedge clk);
                    reset_wait_v2 = reset_wait_v2 + 1;
                    if (reset_wait_v2 > WAIT_LIMIT) begin
                        $fatal(1, "Timeout waiting for V2 reset-test batch");
                    end
                end
                req_v2 = {N_REQ{1'b0}};
            end
        join

        // Allow V1 two columns and V2 ROW_HEAD plus one column to transfer.
        repeat (2) @(posedge clk);
        @(negedge clk);
        manual_v1_ready = 1'b0;
        manual_v2_word_ready = 1'b0;
        manual_rx_ready = 1'b0;
        repeat (2) @(posedge clk);
        @(negedge clk);
        if ((aer_valid_v1 !== 1'b1) || (aer_valid_v2 !== 1'b1)) begin
            $fatal(1, "Reset test did not reach active partial transfers");
        end
        if ((expected_v1_read >= expected_v1_write) ||
            (expected_v2_read >= expected_v2_write)) begin
            $fatal(1, "Reset test unexpectedly drained all accepted events");
        end

        rst = 1'b1;
        repeat (3) @(posedge clk);
        @(negedge clk);
        if ((aer_valid_v1 !== 1'b0) || (aer_valid_v2 !== 1'b0) ||
            (rx_out_valid !== 1'b0)) begin
            $fatal(1, "Reset failed to abandon pending batch/frame/output");
        end
        if ((req_ack_v1 !== {N_REQ{1'b0}}) ||
            (req_ack_v2 !== {N_REQ{1'b0}})) begin
            $fatal(1, "Request acknowledgement asserted during reset");
        end

        @(negedge clk);
        rst = 1'b0;
        pattern_enable = 1'b1;
        manual_v1_ready = 1'b1;
        manual_v2_word_ready = 1'b1;
        manual_rx_ready = 1'b1;
        @(negedge clk);
        run_mask_case(10, 16'h8421, 4, 0);
        $display("RESET_RECOVERY_PASS");

        if (protocol_error_count !== 32'd0) begin
            $fatal(1, "Integrated valid traffic raised %0d protocol errors",
                   protocol_error_count);
        end
        if (v2_frame_open) begin
            $fatal(1, "Simulation ended inside a V2 frame");
        end
        if ((expected_v1_read != expected_v1_write) ||
            (expected_v2_read != expected_v2_write)) begin
            $fatal(1, "Final accepted-event scoreboard is not empty");
        end
        if ((lifetime_v1_stalls == 0) ||
            (lifetime_v2_word_stalls == 0) ||
            (lifetime_rx_stalls == 0)) begin
            $fatal(1, "Missing stall coverage: V1=%0d V2word=%0d RX=%0d",
                   lifetime_v1_stalls,
                   lifetime_v2_word_stalls,
                   lifetime_rx_stalls);
        end

        $display("AER_INTEGRATED_COMPARE_PASS k_cases=%0d aggregate_v1_words=%0d aggregate_v2_words=%0d stalls=%0d/%0d/%0d",
                 measured_cases,
                 aggregate_v1_words, aggregate_v2_words,
                 lifetime_v1_stalls,
                 lifetime_v2_word_stalls,
                 lifetime_rx_stalls);
        $finish;
    end

endmodule
