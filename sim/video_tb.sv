module video_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset = 1;
    reg [4:0] raw = 0;
    wire [4:0] levels;
    wire hs, vs, frame_tick, line_late, action;
    wire [11:0] rgb;
    wire [2:0] mode;
    buttons #(.SAMPLE_CYCLES(10)) keys (
        .clk(clk), .reset(reset), .raw(raw), .frame_tick(frame_tick),
        .levels(levels), .action(action)
    );
    starbreak_video dut (
        .clk(clk), .reset(reset), .action(action), .mute(1'b1), .axis_x(8'sd0), .axis_y(8'sd0),
        .frame_tick(frame_tick), .hs(hs), .vs(vs), .rgb(rgb), .mode(mode),
        .lives(), .line_late(line_late)
    );

    integer pixel_x, pixel_y, hs_low, vs_low, lit, preview;
    initial begin
        repeat (4) @(negedge clk);
        reset = 0;
        wait (dut.x == 0 && dut.y == 0);
        // The scan coordinates precede the registered RGB and sync by two rising edges.
        repeat (3) @(negedge clk);
        hs_low = 0;
        vs_low = 0;
        lit = 0;
        preview = $fopen("build/title.ppm", "w");
        if (!preview)
            $fatal(1, "Create build/ before running the test");
        $fwrite(preview, "P3\n320 240\n15\n");
        for (pixel_y = 0; pixel_y < 525; pixel_y = pixel_y + 1) begin
            for (pixel_x = 0; pixel_x < 800; pixel_x = pixel_x + 1) begin
                if (hs !== !(pixel_x >= 656 && pixel_x < 752) ||
                    vs !== !(pixel_y >= 490 && pixel_y < 492))
                    $fatal(1, "Sync mismatch at %0d,%0d", pixel_x, pixel_y);
                if (!hs) hs_low = hs_low + 1;
                if (!vs) vs_low = vs_low + 1;
                if (pixel_x < 640 && pixel_y < 480) begin
                    if ((^rgb === 1'bx) || rgb == 0)
                        $fatal(1, "Missing visible pixel at %0d,%0d", pixel_x, pixel_y);
                    lit = lit + 1;
                    if (pixel_x % 2 == 0 && pixel_y % 2 == 0)
                        $fwrite(preview, "%0d %0d %0d\n", rgb[11:8], rgb[7:4], rgb[3:0]);
                end else if (rgb !== 0)
                    $fatal(1, "Nonblack blanking");
                if (pixel_x == 700 && pixel_y == 479)
                    raw = 5'b10000;
                @(negedge clk);
            end
        end
        $fclose(preview);
        if (lit != 307200 || hs_low != 96*525 || vs_low != 2*800 ||
            line_late || mode != 1 || !levels[4] || action)
            $fatal(1, "VGA timing, line buffer or start button verification failed");
        $display("VGA: 420000 clocks, 307200 active pixels, no late lines; center button starts countdown");
        $finish;
    end
endmodule
