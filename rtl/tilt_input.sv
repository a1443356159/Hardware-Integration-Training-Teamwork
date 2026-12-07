module tilt_input #(
    parameter SWAP_AXES = 0, INVERT_X = 1, INVERT_Y = 0
) (
    input wire clk, reset, enabled, recenter, online, sample_valid,
    input wire signed [11:0] sample_x, sample_y,
    output reg calibrated, shake,
    output wire signed [7:0] axis_x, axis_y
);
    localparam signed [13:0] SHAKE_TRIGGER = 180, SHAKE_RELEASE = 90;
    reg signed [16:0] sum_x, sum_y;
    reg signed [12:0] center_x, center_y, smooth_x, smooth_y;
    reg [4:0] samples;
    reg [1:0] peaks;
    reg [5:0] window_left;
    reg last_positive, armed;

    wire signed [11:0] raw_x = SWAP_AXES ? sample_y : sample_x;
    wire signed [11:0] raw_y = SWAP_AXES ? sample_x : sample_y;
    wire signed [12:0] x = INVERT_X ? -$signed({raw_x[11], raw_x}) : $signed({raw_x[11], raw_x});
    wire signed [12:0] y = INVERT_Y ? -$signed({raw_y[11], raw_y}) : $signed({raw_y[11], raw_y});
    wire signed [16:0] next_sum_x = sum_x + {{4{x[12]}}, x};
    wire signed [16:0] next_sum_y = sum_y + {{4{y[12]}}, y};
    wire signed [13:0] residual_x = $signed({x[12], x}) - $signed({smooth_x[12], smooth_x});
    wire signed [13:0] residual_y = $signed({y[12], y}) - $signed({smooth_y[12], smooth_y});
    wire positive = residual_x >= SHAKE_TRIGGER;
    wire crossed = positive || residual_x <= -SHAKE_TRIGGER;

    function automatic signed [7:0] normalize(input signed [13:0] displacement);
        reg signed [13:0] magnitude, scaled;
        begin
            magnitude = displacement < 0 ? -displacement : displacement;
            scaled = (magnitude - 14'sd35) >>> 2;
            if (scaled <= 0)
                normalize = 0;
            else if (scaled >= 127)
                normalize = displacement < 0 ? -8'sd127 : 8'sd127;
            else
                normalize = displacement < 0 ? -$signed(scaled[7:0]) : $signed(scaled[7:0]);
        end
    endfunction

    assign axis_x = calibrated ? normalize($signed({smooth_x[12], smooth_x}) -
                                           $signed({center_x[12], center_x})) : 8'sd0;
    assign axis_y = calibrated ? normalize($signed({smooth_y[12], smooth_y}) -
                                           $signed({center_y[12], center_y})) : 8'sd0;

    always @(posedge clk) begin
        shake <= 0;
        if (reset || !enabled || !online || recenter) begin
            calibrated <= 0;
            samples <= 0;
            sum_x <= 0;
            sum_y <= 0;
            center_x <= 0;
            center_y <= 0;
            smooth_x <= 0;
            smooth_y <= 0;
            peaks <= 0;
            window_left <= 0;
            last_positive <= 0;
            armed <= 1;
        end else if (sample_valid) begin
            if (!calibrated) begin
                sum_x <= next_sum_x;
                sum_y <= next_sum_y;
                samples <= samples + 1'b1;
                if (samples == 31) begin
                    center_x <= $signed(next_sum_x) >>> 5;
                    center_y <= $signed(next_sum_y) >>> 5;
                    smooth_x <= $signed(next_sum_x) >>> 5;
                    smooth_y <= $signed(next_sum_y) >>> 5;
                    calibrated <= 1;
                end
            end else begin
                smooth_x <= smooth_x + (residual_x >>> 3);
                smooth_y <= smooth_y + (residual_y >>> 3);
                if (window_left != 0)
                    window_left <= window_left - 1'b1;
                if (residual_x > -SHAKE_RELEASE && residual_x < SHAKE_RELEASE)
                    armed <= 1;
                if (crossed && (armed || positive != last_positive)) begin
                    armed <= 0;
                    last_positive <= positive;
                    if (window_left == 0) begin
                        window_left <= 45;
                        peaks <= 1;
                    end else if (positive != last_positive) begin
                        if (peaks == 3) begin
                            shake <= 1;
                            window_left <= 0;
                            peaks <= 0;
                        end else begin
                            peaks <= peaks + 1'b1;
                        end
                    end
                end
            end
        end
    end
endmodule
