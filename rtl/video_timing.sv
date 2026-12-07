module video_timing (
    input  wire clk, reset,
    output reg  [9:0] x, y,
    output wire active, hsync, vsync,
    output wire frame_tick
);
    always @(posedge clk) begin
        if (reset) begin
            x <= 0;
            y <= 10'd520;
        end else if (x == 799) begin
            x <= 0;
            y <= y == 524 ? 10'd0 : y + 1'b1;
        end else begin
            x <= x + 1'b1;
        end
    end

    assign active = x < 640 && y < 480;
    assign hsync = !(x >= 656 && x < 752);
    assign vsync = !(y >= 490 && y < 492);
    assign frame_tick = x == 0 && y == 480;
endmodule
