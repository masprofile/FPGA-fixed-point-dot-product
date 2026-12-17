`timescale 1ns/1ps

module tb_dot_product;
    parameter integer TERMS = 1;
    parameter integer VECTORS = 1;
    reg clk = 0;
    always #5 clk = !clk;
    reg rst = 1;
    reg running = 0;
    reg in_valid = 0;
    wire in_ready;
    reg signed [15:0] in_a = 0;
    reg signed [15:0] in_b = 0;
    reg in_last = 0;
    wire out_valid;
    reg out_ready = 0;
    wire signed [15:0] out_value;
    wire out_saturated;

    dot_product dut (.*);

    reg [32:0] stimulus [0:TERMS-1];
    reg [16:0] golden [0:VECTORS-1];
    integer sent = 0;
    integer received = 0;
    integer cycle = 0;
    integer drain_cycles = 0;
    reg input_accepted = 0;
    reg was_stalled = 0;
    reg [16:0] held_output;
    reg [31:0] random_bits = 32'h2908f70b;

    initial begin
        $readmemh("stimulus.hex", stimulus);
        $readmemh("golden.hex", golden);
        if ($test$plusargs("vcd")) begin
            $dumpfile("dot_product.vcd");
            $dumpvars(0, tb_dot_product);
        end

        // Introduce a partial vector, then verify reset discards it.
        repeat (2) @(negedge clk);
        rst = 0;
        in_valid = 1;
        in_a = 16'sd256;
        in_b = 16'sd256;
        @(posedge clk);
        if (!in_ready) $fatal(1, "Partial vector was not accepted");
        @(negedge clk);
        if (out_valid !== 1'b0) $fatal(1, "Result before in_last");
        rst = 1;
        in_valid = 0;
        @(negedge clk);
        #1 rst = 0;
        running = 1;
    end

    always @(negedge clk) begin
        if (running) begin
            random_bits = {random_bits[30:0],
                           random_bits[31] ^ random_bits[21] ^
                           random_bits[1] ^ random_bits[0]};
            out_ready = random_bits[1] && random_bits[8];
            if (!in_valid || input_accepted) begin
                in_valid = (sent < TERMS) && (random_bits[4] | random_bits[11]);
                if (in_valid) {in_last, in_a, in_b} = stimulus[sent];
            end
        end
    end

    always @(posedge clk) begin
        if (running) begin
            cycle = cycle + 1;
            if (cycle > TERMS * 16 + 1000) $fatal(1, "Timed out");
            input_accepted = in_valid && in_ready;
            if (was_stalled && (out_valid !== 1'b1 ||
                                {out_saturated, out_value} !== held_output))
                $fatal(1, "Output changed during backpressure");
            was_stalled = out_valid && !out_ready;
            held_output = {out_saturated, out_value};

            if (out_valid && out_ready) begin
                if (received >= VECTORS) $fatal(1, "Unexpected extra result");
                if ({out_saturated, out_value} !== golden[received])
                    $fatal(1, "Vector %0d: got %05x, expected %05x",
                           received, {out_saturated, out_value}, golden[received]);
                received = received + 1;
            end
            if (input_accepted) sent = sent + 1;

            if (sent == TERMS && received == VECTORS) begin
                drain_cycles = drain_cycles + 1;
                if (drain_cycles == 8) begin
                    $display("PASS dot product: %0d vectors, %0d input pairs", received, sent);
                    $finish;
                end
            end
        end
    end
endmodule
