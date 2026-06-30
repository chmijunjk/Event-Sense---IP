`timescale 1ns / 1ps

module tb_eventsense_selfcheck;

    localparam MAX_SAMPLES = 10000;

    reg clk;
    reg rst;
    reg in_valid;
    reg [11:0] sample_in;

    wire out_valid;
    wire [11:0] smooth_out;
    wire signed [15:0] baseline_out;
    wire signed [15:0] corrected_out;
    wire freeze_baseline;
    wire event_flag;
    wire signed [15:0] event_value;

    integer raw_mem [0:MAX_SAMPLES-1];
    integer exp_smooth [0:MAX_SAMPLES-1];
    integer exp_baseline [0:MAX_SAMPLES-1];
    integer exp_corrected [0:MAX_SAMPLES-1];
    integer exp_event_flag [0:MAX_SAMPLES-1];
    integer exp_event_value [0:MAX_SAMPLES-1];

    integer vector_file;
    integer fields;
    integer sample_count;
    integer drive_index;
    integer out_index;
    integer mismatch_count;

    integer raw_tmp;
    integer smooth_tmp;
    integer baseline_tmp;
    integer corrected_tmp;
    integer event_flag_tmp;
    integer event_value_tmp;

    eventsense_top dut (
        .clk(clk),
        .rst(rst),
        .in_valid(in_valid),
        .sample_in(sample_in),
        .out_valid(out_valid),
        .smooth_out(smooth_out),
        .baseline_out(baseline_out),
        .corrected_out(corrected_out),
        .freeze_baseline(freeze_baseline),
        .event_flag(event_flag),
        .event_value(event_value)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    task report_mismatch;
        input integer index;
        input [8*32-1:0] field_name;
        input integer expected;
        input integer actual;
        begin
            mismatch_count = mismatch_count + 1;
            $display(
                "MISMATCH sample=%0d field=%0s expected=%0d actual=%0d",
                index,
                field_name,
                expected,
                actual
            );
        end
    endtask

    task load_vectors;
        begin
            sample_count = 0;
            vector_file = $fopen("data/rtl_expected_vectors.txt", "r");
            if (vector_file == 0) begin
                $fatal(1, "Could not open data/rtl_expected_vectors.txt");
            end

            while (!$feof(vector_file)) begin
                fields = $fscanf(
                    vector_file,
                    "%d %d %d %d %d %d\n",
                    raw_tmp,
                    smooth_tmp,
                    baseline_tmp,
                    corrected_tmp,
                    event_flag_tmp,
                    event_value_tmp
                );

                if (fields == 6) begin
                    if (sample_count >= MAX_SAMPLES) begin
                        $fatal(1, "Too many samples in vector file");
                    end
                    raw_mem[sample_count] = raw_tmp;
                    exp_smooth[sample_count] = smooth_tmp;
                    exp_baseline[sample_count] = baseline_tmp;
                    exp_corrected[sample_count] = corrected_tmp;
                    exp_event_flag[sample_count] = event_flag_tmp;
                    exp_event_value[sample_count] = event_value_tmp;
                    sample_count = sample_count + 1;
                end else if (fields != -1) begin
                    $fatal(1, "Malformed vector line near sample %0d", sample_count);
                end
            end
            $fclose(vector_file);

            if (sample_count == 0) begin
                $fatal(1, "No vectors loaded");
            end
            $display("Loaded %0d RTL self-check vectors", sample_count);
        end
    endtask

    always @(posedge clk) begin
        #1;
        if (rst) begin
            out_index = 0;
        end else if (out_valid) begin
            if (out_index >= sample_count) begin
                $fatal(1, "RTL produced more outputs than expected");
            end

            if (smooth_out !== exp_smooth[out_index][11:0]) begin
                report_mismatch(out_index, "smooth", exp_smooth[out_index], smooth_out);
            end
            if ($signed(baseline_out) !== exp_baseline[out_index]) begin
                report_mismatch(out_index, "baseline", exp_baseline[out_index], $signed(baseline_out));
            end
            if ($signed(corrected_out) !== exp_corrected[out_index]) begin
                report_mismatch(out_index, "corrected", exp_corrected[out_index], $signed(corrected_out));
            end
            if (event_flag !== exp_event_flag[out_index][0]) begin
                report_mismatch(out_index, "event_flag", exp_event_flag[out_index], event_flag);
            end
            if ($signed(event_value) !== exp_event_value[out_index]) begin
                report_mismatch(out_index, "event_value", exp_event_value[out_index], $signed(event_value));
            end

            if (mismatch_count > 20) begin
                $fatal(1, "Stopping after too many mismatches");
            end

            out_index = out_index + 1;
        end
    end

    initial begin
        load_vectors();

        rst = 1'b1;
        in_valid = 1'b0;
        sample_in = 12'd0;
        out_index = 0;
        mismatch_count = 0;

        repeat (5) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;

        for (drive_index = 0; drive_index < sample_count; drive_index = drive_index + 1) begin
            @(negedge clk);
            in_valid = 1'b1;
            sample_in = raw_mem[drive_index][11:0];
        end

        @(negedge clk);
        in_valid = 1'b0;
        sample_in = 12'd0;

        repeat (10) @(posedge clk);

        if (out_index != sample_count) begin
            $fatal(1, "Expected %0d outputs, observed %0d", sample_count, out_index);
        end

        if (mismatch_count != 0) begin
            $fatal(1, "EventSense RTL self-check failed with %0d mismatches", mismatch_count);
        end

        $display("PASS: EventSense RTL matched Python golden model for %0d samples", sample_count);
        $finish;
    end

endmodule
