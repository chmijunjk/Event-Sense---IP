`timescale 1ns / 1ps

module tb_aer_flat_compare #(
    parameter integer N_ROWS = 16,
    parameter integer N_COLS = 16
);

    localparam integer N_REQ  = N_ROWS * N_COLS;
    localparam integer ADDR_W = $clog2(N_REQ);

    localparam integer MAX_QUEUE = 2 * N_REQ;
    localparam integer TASK_TIMEOUT_CYCLES = 4 * N_REQ;
    localparam integer GLOBAL_TIMEOUT_CYCLES = 12 * N_REQ + 1000;
    localparam integer RR_CYCLES_TO_CHECK = 2;
    localparam integer STARVE_GRANTS = 2 * N_REQ;
    localparam integer VICTIM_INDEX = N_REQ - 1;

    // Directed-test addresses are derived from N_REQ so the regression also
    // remains valid for the supported 8x8 and 32x32 configurations.
    localparam integer INDEX_Q1 = N_REQ / 4;
    localparam integer INDEX_Q2 = N_REQ / 2;
    localparam integer INDEX_Q3 = (3 * N_REQ) / 4;
    localparam integer SPARSE_LOW_INDEX  = 1;
    localparam integer SPARSE_MID_INDEX  = N_REQ / 2;
    localparam integer SPARSE_HIGH_INDEX = N_REQ - 1;
    localparam integer SPARSE_SEED_INDEX = N_REQ - 2;

    reg clk;
    reg rst;

    reg  [N_REQ-1:0] req_v0;
    wire [N_REQ-1:0] req_ack_v0;
    wire             aer_valid_v0;
    reg              aer_ready_v0;
    wire [ADDR_W-1:0] aer_addr_v0;

    reg  [N_REQ-1:0] req_v1;
    wire [N_REQ-1:0] req_ack_v1;
    wire             aer_valid_v1;
    reg              aer_ready_v1;
    wire [ADDR_W-1:0] aer_addr_v1;

    reg [ADDR_W-1:0] expected_v0 [0:MAX_QUEUE-1];
    reg [ADDR_W-1:0] expected_v1 [0:MAX_QUEUE-1];
    integer v0_queue_write;
    integer v0_queue_read;
    integer v1_queue_write;
    integer v1_queue_read;

    integer v0_accept_count;
    integer v0_emit_count;
    integer v1_accept_count;
    integer v1_emit_count;
    integer v0_service_count [0:N_REQ-1];
    integer v1_service_count [0:N_REQ-1];
    integer last_ack_v0;
    integer last_ack_v1;
    integer decoded_ack_v0;
    integer decoded_ack_v1;

    reg prior_stall_v0;
    reg prior_stall_v1;
    reg [ADDR_W-1:0] stalled_addr_v0;
    reg [ADDR_W-1:0] stalled_addr_v1;
    integer stall_cycles_v0;
    integer stall_cycles_v1;

    integer monitor_index;
    integer test_index;
    integer expected_index;
    integer wait_cycles;

    integer single_checks;
    integer rr_cycle_accepts;
    integer fixed_low_services;
    integer fixed_victim_services;
    integer rr_low_services;
    integer rr_victim_services;
    integer directed_stalls_v0;
    integer directed_stalls_v1;
    integer replace_checks;
    integer sparse_wrap_checks;
    integer stalled_reset_checks;

    aer_v0_top #(
        .N_ROWS(N_ROWS),
        .N_COLS(N_COLS)
    ) dut_v0 (
        .clk(clk),
        .rst(rst),
        .req(req_v0),
        .req_ack(req_ack_v0),
        .aer_valid(aer_valid_v0),
        .aer_ready(aer_ready_v0),
        .aer_addr(aer_addr_v0)
    );

    aer_v1_top #(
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

    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Returns -1 for zero, -2 for X/Z, -3 for a multi-hot value, or the
    // asserted bit index for a legal one-hot acknowledgement.
    function automatic integer decode_onehot;
        input [N_REQ-1:0] value;
        integer bit_index;
        integer one_count;
        integer found_index;
        integer has_unknown;
        begin
            one_count = 0;
            found_index = -1;
            has_unknown = 0;
            for (bit_index = 0;
                 bit_index < N_REQ;
                 bit_index = bit_index + 1) begin
                if (value[bit_index] === 1'b1) begin
                    one_count = one_count + 1;
                    found_index = bit_index;
                end else if (value[bit_index] !== 1'b0) begin
                    has_unknown = 1;
                end
            end

            if (has_unknown != 0) begin
                decode_onehot = -2;
            end else if (one_count == 0) begin
                decode_onehot = -1;
            end else if (one_count == 1) begin
                decode_onehot = found_index;
            end else begin
                decode_onehot = -3;
            end
        end
    endfunction

    task automatic apply_reset;
        begin
            @(negedge clk);
            req_v0 = {N_REQ{1'b0}};
            req_v1 = {N_REQ{1'b0}};
            aer_ready_v0 = 1'b0;
            aer_ready_v1 = 1'b0;
            rst = 1'b1;
            repeat (3) @(posedge clk);
            @(negedge clk);
            rst = 1'b0;
            aer_ready_v0 = 1'b1;
            aer_ready_v1 = 1'b1;
            @(negedge clk);
        end
    endtask

    task automatic wait_v0_accepts;
        input integer target_count;
        integer local_wait;
        begin
            local_wait = 0;
            while (v0_accept_count < target_count) begin
                @(negedge clk);
                local_wait = local_wait + 1;
                if (local_wait > TASK_TIMEOUT_CYCLES) begin
                    $fatal(1, "V0 timeout waiting for %0d accepts (got %0d)",
                           target_count, v0_accept_count);
                end
            end
            if (v0_accept_count != target_count) begin
                $fatal(1, "V0 accept count skipped %0d (got %0d)",
                       target_count, v0_accept_count);
            end
        end
    endtask

    task automatic wait_v1_accepts;
        input integer target_count;
        integer local_wait;
        begin
            local_wait = 0;
            while (v1_accept_count < target_count) begin
                @(negedge clk);
                local_wait = local_wait + 1;
                if (local_wait > TASK_TIMEOUT_CYCLES) begin
                    $fatal(1, "V1 timeout waiting for %0d accepts (got %0d)",
                           target_count, v1_accept_count);
                end
            end
            if (v1_accept_count != target_count) begin
                $fatal(1, "V1 accept count skipped %0d (got %0d)",
                       target_count, v1_accept_count);
            end
        end
    endtask

    task automatic wait_v0_emits;
        input integer target_count;
        integer local_wait;
        begin
            local_wait = 0;
            while (v0_emit_count < target_count) begin
                @(negedge clk);
                local_wait = local_wait + 1;
                if (local_wait > TASK_TIMEOUT_CYCLES) begin
                    $fatal(1, "V0 timeout waiting for %0d emissions (got %0d)",
                           target_count, v0_emit_count);
                end
            end
            if (v0_emit_count != target_count) begin
                $fatal(1, "V0 emission count skipped %0d (got %0d)",
                       target_count, v0_emit_count);
            end
        end
    endtask

    task automatic wait_v1_emits;
        input integer target_count;
        integer local_wait;
        begin
            local_wait = 0;
            while (v1_emit_count < target_count) begin
                @(negedge clk);
                local_wait = local_wait + 1;
                if (local_wait > TASK_TIMEOUT_CYCLES) begin
                    $fatal(1, "V1 timeout waiting for %0d emissions (got %0d)",
                           target_count, v1_emit_count);
                end
            end
            if (v1_emit_count != target_count) begin
                $fatal(1, "V1 emission count skipped %0d (got %0d)",
                       target_count, v1_emit_count);
            end
        end
    endtask

    task automatic send_single_v0;
        input integer request_index;
        integer start_accepts;
        integer start_emits;
        begin
            start_accepts = v0_accept_count;
            start_emits = v0_emit_count;
            @(negedge clk);
            req_v0 = {N_REQ{1'b0}};
            req_v0[request_index] = 1'b1;
            aer_ready_v0 = 1'b1;

            wait_v0_accepts(start_accepts + 1);
            if (last_ack_v0 != request_index) begin
                $fatal(1, "V0 single request %0d acknowledged %0d",
                       request_index, last_ack_v0);
            end
            req_v0 = {N_REQ{1'b0}};
            wait_v0_emits(start_emits + 1);
            if (v0_queue_read != v0_queue_write) begin
                $fatal(1, "V0 single-request scoreboard did not drain");
            end
        end
    endtask

    task automatic send_single_v1;
        input integer request_index;
        integer start_accepts;
        integer start_emits;
        begin
            start_accepts = v1_accept_count;
            start_emits = v1_emit_count;
            @(negedge clk);
            req_v1 = {N_REQ{1'b0}};
            req_v1[request_index] = 1'b1;
            aer_ready_v1 = 1'b1;

            wait_v1_accepts(start_accepts + 1);
            if (last_ack_v1 != request_index) begin
                $fatal(1, "V1 single request %0d acknowledged %0d",
                       request_index, last_ack_v1);
            end
            req_v1 = {N_REQ{1'b0}};
            wait_v1_emits(start_emits + 1);
            if (v1_queue_read != v1_queue_write) begin
                $fatal(1, "V1 single-request scoreboard did not drain");
            end
        end
    endtask

    // Each req_ack accepts an event into a one-entry output slot. The queues
    // therefore compare downstream emissions separately, including cycles in
    // which an old event is consumed and a new event replaces it.
    always @(posedge clk) begin
        if (rst) begin
            v0_queue_write = 0;
            v0_queue_read = 0;
            v1_queue_write = 0;
            v1_queue_read = 0;
            v0_accept_count = 0;
            v0_emit_count = 0;
            v1_accept_count = 0;
            v1_emit_count = 0;
            last_ack_v0 = -1;
            last_ack_v1 = -1;
            decoded_ack_v0 = -1;
            decoded_ack_v1 = -1;
            prior_stall_v0 = 1'b0;
            prior_stall_v1 = 1'b0;
            stalled_addr_v0 = {ADDR_W{1'b0}};
            stalled_addr_v1 = {ADDR_W{1'b0}};
            stall_cycles_v0 = 0;
            stall_cycles_v1 = 0;
            for (monitor_index = 0;
                 monitor_index < N_REQ;
                 monitor_index = monitor_index + 1) begin
                v0_service_count[monitor_index] = 0;
                v1_service_count[monitor_index] = 0;
            end
        end else begin
            decoded_ack_v0 = decode_onehot(req_ack_v0);
            decoded_ack_v1 = decode_onehot(req_ack_v1);

            if (decoded_ack_v0 == -2) begin
                $fatal(1, "V0 req_ack contains X/Z: %b", req_ack_v0);
            end else if (decoded_ack_v0 == -3) begin
                $fatal(1, "V0 req_ack is not onehot-or-zero: %b", req_ack_v0);
            end
            if (decoded_ack_v1 == -2) begin
                $fatal(1, "V1 req_ack contains X/Z: %b", req_ack_v1);
            end else if (decoded_ack_v1 == -3) begin
                $fatal(1, "V1 req_ack is not onehot-or-zero: %b", req_ack_v1);
            end

            if (prior_stall_v0) begin
                if ((aer_valid_v0 !== 1'b1) ||
                    (aer_addr_v0 !== stalled_addr_v0)) begin
                    $fatal(1,
                           "V0 output changed while stalled: expected %0d, got valid=%b addr=%0d",
                           stalled_addr_v0, aer_valid_v0, aer_addr_v0);
                end
            end
            if (prior_stall_v1) begin
                if ((aer_valid_v1 !== 1'b1) ||
                    (aer_addr_v1 !== stalled_addr_v1)) begin
                    $fatal(1,
                           "V1 output changed while stalled: expected %0d, got valid=%b addr=%0d",
                           stalled_addr_v1, aer_valid_v1, aer_addr_v1);
                end
            end

            prior_stall_v0 = (aer_valid_v0 === 1'b1) &&
                             (aer_ready_v0 === 1'b0);
            prior_stall_v1 = (aer_valid_v1 === 1'b1) &&
                             (aer_ready_v1 === 1'b0);
            if (prior_stall_v0) begin
                stalled_addr_v0 = aer_addr_v0;
                stall_cycles_v0 = stall_cycles_v0 + 1;
                if (decoded_ack_v0 != -1) begin
                    $fatal(1, "V0 acknowledged a request while its slot was stalled");
                end
            end
            if (prior_stall_v1) begin
                stalled_addr_v1 = aer_addr_v1;
                stall_cycles_v1 = stall_cycles_v1 + 1;
                if (decoded_ack_v1 != -1) begin
                    $fatal(1, "V1 acknowledged a request while its slot was stalled");
                end
            end

            // Downstream emission uses the address that was accepted earlier.
            if ((aer_valid_v0 === 1'b1) &&
                (aer_ready_v0 === 1'b1)) begin
                if (v0_queue_read >= v0_queue_write) begin
                    $fatal(1, "V0 emitted address %0d with an empty scoreboard",
                           aer_addr_v0);
                end
                if (aer_addr_v0 !== expected_v0[v0_queue_read]) begin
                    $fatal(1, "V0 output mismatch: expected %0d, got %0d",
                           expected_v0[v0_queue_read], aer_addr_v0);
                end
                v0_queue_read = v0_queue_read + 1;
                v0_emit_count = v0_emit_count + 1;
            end
            if ((aer_valid_v1 === 1'b1) &&
                (aer_ready_v1 === 1'b1)) begin
                if (v1_queue_read >= v1_queue_write) begin
                    $fatal(1, "V1 emitted address %0d with an empty scoreboard",
                           aer_addr_v1);
                end
                if (aer_addr_v1 !== expected_v1[v1_queue_read]) begin
                    $fatal(1, "V1 output mismatch: expected %0d, got %0d",
                           expected_v1[v1_queue_read], aer_addr_v1);
                end
                v1_queue_read = v1_queue_read + 1;
                v1_emit_count = v1_emit_count + 1;
            end

            // req_ack is acceptance into the slot, not downstream emission.
            if (decoded_ack_v0 >= 0) begin
                if (req_v0[decoded_ack_v0] !== 1'b1) begin
                    $fatal(1, "V0 ack %0d is not a subset of req=%h",
                           decoded_ack_v0, req_v0);
                end
                if ((aer_valid_v0 === 1'b1) &&
                    (aer_ready_v0 === 1'b0)) begin
                    $fatal(1, "V0 ack occurred without output-slot capacity");
                end
                if (v0_queue_write >= MAX_QUEUE) begin
                    $fatal(1, "V0 scoreboard overflow");
                end
                expected_v0[v0_queue_write] = decoded_ack_v0;
                v0_queue_write = v0_queue_write + 1;
                v0_accept_count = v0_accept_count + 1;
                v0_service_count[decoded_ack_v0] =
                    v0_service_count[decoded_ack_v0] + 1;
                last_ack_v0 = decoded_ack_v0;
            end
            if (decoded_ack_v1 >= 0) begin
                if (req_v1[decoded_ack_v1] !== 1'b1) begin
                    $fatal(1, "V1 ack %0d is not a subset of req=%h",
                           decoded_ack_v1, req_v1);
                end
                if ((aer_valid_v1 === 1'b1) &&
                    (aer_ready_v1 === 1'b0)) begin
                    $fatal(1, "V1 ack occurred without output-slot capacity");
                end
                if (v1_queue_write >= MAX_QUEUE) begin
                    $fatal(1, "V1 scoreboard overflow");
                end
                expected_v1[v1_queue_write] = decoded_ack_v1;
                v1_queue_write = v1_queue_write + 1;
                v1_accept_count = v1_accept_count + 1;
                v1_service_count[decoded_ack_v1] =
                    v1_service_count[decoded_ack_v1] + 1;
                last_ack_v1 = decoded_ack_v1;
            end
        end
    end

    initial begin
        repeat (GLOBAL_TIMEOUT_CYCLES) @(posedge clk);
        $fatal(1, "Global timeout in tb_aer_flat_compare");
    end

    initial begin
        rst = 1'b1;
        req_v0 = {N_REQ{1'b0}};
        req_v1 = {N_REQ{1'b0}};
        aer_ready_v0 = 1'b0;
        aer_ready_v1 = 1'b0;
        single_checks = 0;
        rr_cycle_accepts = 0;
        fixed_low_services = 0;
        fixed_victim_services = 0;
        rr_low_services = 0;
        rr_victim_services = 0;
        directed_stalls_v0 = 0;
        directed_stalls_v1 = 0;
        replace_checks = 0;
        sparse_wrap_checks = 0;
        stalled_reset_checks = 0;

        if (N_REQ < 4) begin
            $fatal(1, "tb_aer_flat_compare requires at least four requesters");
        end

        // Initial synchronous reset.
        repeat (4) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;
        aer_ready_v0 = 1'b1;
        aer_ready_v1 = 1'b1;
        @(negedge clk);

        // Every flattened address must survive an independent accept/output
        // round trip through both implementations.
        for (test_index = 0;
             test_index < N_REQ;
             test_index = test_index + 1) begin
            send_single_v0(test_index);
            send_single_v1(test_index);
            single_checks = single_checks + 2;
        end

        // Explicitly fill each output slot while ready is low, then hold the
        // output stalled for several cycles. Stability is checked above.
        apply_reset();
        @(negedge clk);
        aer_ready_v0 = 1'b0;
        aer_ready_v1 = 1'b0;
        req_v0[INDEX_Q1] = 1'b1;
        req_v1[INDEX_Q3] = 1'b1;
        wait_cycles = 0;
        while ((v0_accept_count < 1) || (v1_accept_count < 1)) begin
            @(negedge clk);
            wait_cycles = wait_cycles + 1;
            if (wait_cycles > TASK_TIMEOUT_CYCLES) begin
                $fatal(1, "Timeout filling outputs for directed stall");
            end
        end
        if ((last_ack_v0 != INDEX_Q1) ||
            (last_ack_v1 != INDEX_Q3)) begin
            $fatal(1, "Directed-stall setup acknowledged wrong requests");
        end
        req_v0 = {N_REQ{1'b0}};
        req_v1 = {N_REQ{1'b0}};
        repeat (4) @(negedge clk);
        if ((stall_cycles_v0 < 3) || (stall_cycles_v1 < 3)) begin
            $fatal(1, "Insufficient directed stalls: V0=%0d V1=%0d",
                   stall_cycles_v0, stall_cycles_v1);
        end
        directed_stalls_v0 = stall_cycles_v0;
        directed_stalls_v1 = stall_cycles_v1;
        aer_ready_v0 = 1'b1;
        aer_ready_v1 = 1'b1;
        wait_v0_emits(1);
        wait_v1_emits(1);

        // Reset must synchronously discard a valid event even when the output
        // is stalled. No queued event may leak out after reset is released.
        apply_reset();
        @(negedge clk);
        aer_ready_v0 = 1'b0;
        aer_ready_v1 = 1'b0;
        req_v0[INDEX_Q1] = 1'b1;
        req_v1[INDEX_Q3] = 1'b1;
        wait_cycles = 0;
        while ((v0_accept_count < 1) || (v1_accept_count < 1)) begin
            @(negedge clk);
            wait_cycles = wait_cycles + 1;
            if (wait_cycles > TASK_TIMEOUT_CYCLES) begin
                $fatal(1, "Timeout filling outputs for stalled-reset test");
            end
        end
        if ((last_ack_v0 != INDEX_Q1) ||
            (last_ack_v1 != INDEX_Q3)) begin
            $fatal(1, "Stalled-reset setup acknowledged wrong requests");
        end
        req_v0 = {N_REQ{1'b0}};
        req_v1 = {N_REQ{1'b0}};
        repeat (2) @(negedge clk);
        if ((aer_valid_v0 !== 1'b1) || (aer_valid_v1 !== 1'b1)) begin
            $fatal(1, "Stalled-reset setup did not retain both valid outputs");
        end

        rst = 1'b1;
        @(posedge clk);
        @(negedge clk);
        if ((aer_valid_v0 !== 1'b0) || (aer_valid_v1 !== 1'b0) ||
            (req_ack_v0 !== {N_REQ{1'b0}}) ||
            (req_ack_v1 !== {N_REQ{1'b0}})) begin
            $fatal(1,
                   "Reset did not clear stalled outputs/acks: valid=%b/%b ack=%h/%h",
                   aer_valid_v0, aer_valid_v1, req_ack_v0, req_ack_v1);
        end

        rst = 1'b0;
        aer_ready_v0 = 1'b1;
        aer_ready_v1 = 1'b1;
        repeat (2) @(negedge clk);
        if ((v0_emit_count != 0) || (v1_emit_count != 0) ||
            (v0_queue_read != v0_queue_write) ||
            (v1_queue_read != v1_queue_write)) begin
            $fatal(1,
                   "A pre-reset stalled event leaked after reset: emits=%0d/%0d",
                   v0_emit_count, v1_emit_count);
        end
        stalled_reset_checks = 2;

        // Fixed priority must choose the lowest simultaneous requester.
        apply_reset();
        @(negedge clk);
        req_v0[INDEX_Q1] = 1'b1;
        req_v0[INDEX_Q2] = 1'b1;
        req_v0[INDEX_Q3] = 1'b1;
        wait_v0_accepts(1);
        if (last_ack_v0 != INDEX_Q1) begin
            $fatal(1,
                   "Fixed priority chose %0d instead of lowest request %0d",
                   last_ack_v0, INDEX_Q1);
        end
        req_v0 = {N_REQ{1'b0}};
        wait_v0_emits(1);

        // With all requests continuously asserted after reset, RR must walk
        // 0..N_REQ-1 and wrap, with no duplicates or skips.
        apply_reset();
        @(negedge clk);
        req_v1 = {N_REQ{1'b1}};
        for (expected_index = 0;
             expected_index < RR_CYCLES_TO_CHECK * N_REQ;
             expected_index = expected_index + 1) begin
            wait_v1_accepts(expected_index + 1);
            if (last_ack_v1 != (expected_index % N_REQ)) begin
                $fatal(1,
                       "RR sequence position %0d expected %0d, got %0d",
                       expected_index, expected_index % N_REQ,
                       last_ack_v1);
            end
        end
        rr_cycle_accepts = v1_accept_count;
        req_v1 = {N_REQ{1'b0}};
        wait_v1_emits(rr_cycle_accepts);
        if (v1_queue_read != v1_queue_write) begin
            $fatal(1, "RR-cycle scoreboard did not drain");
        end

        // Seed rr_ptr immediately below the wrap point, then present a sparse
        // set spanning both sides. The expected order proves that the suffix
        // scan wins first and that the next arbitration wraps to low indexes.
        apply_reset();
        @(negedge clk);
        req_v1[SPARSE_SEED_INDEX] = 1'b1;
        wait_v1_accepts(1);
        if (last_ack_v1 != SPARSE_SEED_INDEX) begin
            $fatal(1, "Sparse-wrap seed expected %0d, got %0d",
                   SPARSE_SEED_INDEX, last_ack_v1);
        end
        req_v1 = {N_REQ{1'b0}};
        wait_v1_emits(1);

        @(negedge clk);
        req_v1[SPARSE_LOW_INDEX] = 1'b1;
        req_v1[SPARSE_MID_INDEX] = 1'b1;
        req_v1[SPARSE_HIGH_INDEX] = 1'b1;

        wait_v1_accepts(2);
        if (last_ack_v1 != SPARSE_HIGH_INDEX) begin
            $fatal(1, "Sparse-wrap first expected %0d, got %0d",
                   SPARSE_HIGH_INDEX, last_ack_v1);
        end
        req_v1[SPARSE_HIGH_INDEX] = 1'b0;

        wait_v1_accepts(3);
        if (last_ack_v1 != SPARSE_LOW_INDEX) begin
            $fatal(1, "Sparse-wrap second expected %0d, got %0d",
                   SPARSE_LOW_INDEX, last_ack_v1);
        end
        req_v1[SPARSE_LOW_INDEX] = 1'b0;

        wait_v1_accepts(4);
        if (last_ack_v1 != SPARSE_MID_INDEX) begin
            $fatal(1, "Sparse-wrap third expected %0d, got %0d",
                   SPARSE_MID_INDEX, last_ack_v1);
        end
        req_v1[SPARSE_MID_INDEX] = 1'b0;
        wait_v1_emits(4);
        if (v1_queue_read != v1_queue_write) begin
            $fatal(1, "Sparse-wrap scoreboard did not drain");
        end
        sparse_wrap_checks = 3;

        // Identical sustained sources make request 0 immediately replenish
        // after every ack while the high-index victim remains pending. Fixed
        // priority must demonstrate starvation; RR must service the victim.
        apply_reset();
        @(negedge clk);
        req_v0[0] = 1'b1;
        req_v0[VICTIM_INDEX] = 1'b1;
        req_v1[0] = 1'b1;
        req_v1[VICTIM_INDEX] = 1'b1;

        wait_cycles = 0;
        while ((v0_accept_count < STARVE_GRANTS) ||
               (v1_accept_count < STARVE_GRANTS)) begin
            @(negedge clk);
            if (v0_accept_count >= STARVE_GRANTS) begin
                req_v0 = {N_REQ{1'b0}};
            end
            if (v1_accept_count >= STARVE_GRANTS) begin
                req_v1 = {N_REQ{1'b0}};
            end
            wait_cycles = wait_cycles + 1;
            if (wait_cycles > TASK_TIMEOUT_CYCLES) begin
                $fatal(1, "Timeout collecting starvation evidence");
            end
        end
        req_v0 = {N_REQ{1'b0}};
        req_v1 = {N_REQ{1'b0}};

        fixed_low_services = v0_service_count[0];
        fixed_victim_services = v0_service_count[VICTIM_INDEX];
        rr_low_services = v1_service_count[0];
        rr_victim_services = v1_service_count[VICTIM_INDEX];

        if ((fixed_low_services != STARVE_GRANTS) ||
            (fixed_victim_services != 0)) begin
            $fatal(1,
                   "Fixed starvation evidence failed: low=%0d victim=%0d",
                   fixed_low_services, fixed_victim_services);
        end
        if ((rr_low_services != (STARVE_GRANTS / 2)) ||
            (rr_victim_services != (STARVE_GRANTS / 2))) begin
            $fatal(1,
                   "RR equal-service evidence failed: low=%0d victim=%0d expected_each=%0d",
                   rr_low_services, rr_victim_services,
                   STARVE_GRANTS / 2);
        end
        wait_v0_emits(STARVE_GRANTS);
        wait_v1_emits(STARVE_GRANTS);
        $display("STARVATION_EVIDENCE fixed(low=%0d victim=%0d) rr(low=%0d victim=%0d)",
                 fixed_low_services, fixed_victim_services,
                 rr_low_services, rr_victim_services);

        // Consume the first event and accept the second on the same edge.
        // The registered valid must stay high and the address must switch to
        // the replacement without an empty cycle in either implementation.
        apply_reset();
        @(negedge clk);
        req_v0[INDEX_Q1] = 1'b1;
        req_v0[INDEX_Q3] = 1'b1;
        req_v1[INDEX_Q1] = 1'b1;
        req_v1[INDEX_Q3] = 1'b1;

        wait_cycles = 0;
        while ((v0_accept_count < 1) || (v1_accept_count < 1)) begin
            @(negedge clk);
            wait_cycles = wait_cycles + 1;
            if (wait_cycles > TASK_TIMEOUT_CYCLES) begin
                $fatal(1, "Timeout waiting for first replacement-test ack");
            end
        end
        if ((last_ack_v0 != INDEX_Q1) ||
            (last_ack_v1 != INDEX_Q1)) begin
            $fatal(1, "Replacement test first grants were V0=%0d V1=%0d",
                   last_ack_v0, last_ack_v1);
        end
        req_v0[INDEX_Q1] = 1'b0;
        req_v1[INDEX_Q1] = 1'b0;

        @(posedge clk);
        @(negedge clk);
        if ((v0_accept_count != 2) || (v0_emit_count != 1) ||
            (aer_valid_v0 !== 1'b1) ||
            (aer_addr_v0 !== INDEX_Q3)) begin
            $fatal(1,
                   "V0 consume/replace inserted a bubble: accepts=%0d emits=%0d valid=%b addr=%0d",
                   v0_accept_count, v0_emit_count,
                   aer_valid_v0, aer_addr_v0);
        end
        if ((v1_accept_count != 2) || (v1_emit_count != 1) ||
            (aer_valid_v1 !== 1'b1) ||
            (aer_addr_v1 !== INDEX_Q3)) begin
            $fatal(1,
                   "V1 consume/replace inserted a bubble: accepts=%0d emits=%0d valid=%b addr=%0d",
                   v1_accept_count, v1_emit_count,
                   aer_valid_v1, aer_addr_v1);
        end
        if ((last_ack_v0 != INDEX_Q3) ||
            (last_ack_v1 != INDEX_Q3)) begin
            $fatal(1,
                   "Replacement grants were V0=%0d V1=%0d, expected %0d",
                   last_ack_v0, last_ack_v1, INDEX_Q3);
        end
        replace_checks = 2;
        req_v0 = {N_REQ{1'b0}};
        req_v1 = {N_REQ{1'b0}};
        wait_v0_emits(2);
        wait_v1_emits(2);

        if ((v0_queue_read != v0_queue_write) ||
            (v1_queue_read != v1_queue_write)) begin
            $fatal(1, "Final scoreboards are not empty");
        end

        $display("AER_FLAT_COMPARE_PASS singles=%0d rr_cycle_accepts=%0d fixed_low=%0d fixed_victim=%0d rr_low=%0d rr_victim=%0d stalls=%0d/%0d replace=%0d sparse_wrap=%0d reset_stall=%0d",
                  single_checks, rr_cycle_accepts,
                  fixed_low_services, fixed_victim_services,
                  rr_low_services, rr_victim_services,
                  directed_stalls_v0, directed_stalls_v1,
                  replace_checks, sparse_wrap_checks,
                  stalled_reset_checks);
        $finish;
    end

endmodule
