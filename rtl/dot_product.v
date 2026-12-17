`timescale 1ns/1ps

module dot_product (
    input  wire                clk,
    input  wire                rst,
    input  wire                in_valid,
    output wire                in_ready,
    input  wire signed [15:0]  in_a,
    input  wire signed [15:0]  in_b,
    input  wire                in_last,
    output reg                 out_valid,
    input  wire                out_ready,
    output reg signed [15:0]   out_value,
    output reg                 out_saturated
);
    // Products have 16 fractional bits. Keep them at full precision until
    // the last pair, including headroom for long vectors.
    reg signed [47:0] accumulator;
    wire signed [31:0] product = in_a * in_b;
    wire signed [47:0] product_extended = {{16{product[31]}}, product};
    wire signed [47:0] sum = accumulator + product_extended;
    wire signed [48:0] sum_extended = {sum[47], sum};
    wire signed [48:0] rounded =
        (sum[47] ? sum_extended + 49'sd127 : sum_extended + 49'sd128) >>> 8;
    wire above_max = rounded > 49'sd32767;
    wire below_min = rounded < -49'sd32768;

    assign in_ready = !rst && (!out_valid || out_ready);

    always @(posedge clk) begin
        if (rst) begin
            accumulator <= 0;
            out_valid <= 0;
            out_value <= 0;
            out_saturated <= 0;
        end else if (in_ready) begin
            out_valid <= in_valid && in_last;
            if (in_valid) begin
                if (in_last) begin
                    accumulator <= 0;
                    out_saturated <= above_max || below_min;
                    if (above_max)
                        out_value <= 16'sh7fff;
                    else if (below_min)
                        out_value <= 16'sh8000;
                    else
                        out_value <= rounded[15:0];
                end else begin
                    accumulator <= sum;
                end
            end
        end
    end
endmodule
