module elite_video_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset = 1;
    wire [11:0] rgb;
    wire late;
    starbreak_video dut (
        .clk(clk), .reset(reset), .action(1'b0), .mute(1'b1),
        .axis_x(8'sd0), .axis_y(8'sd0), .rgb(rgb), .line_late(late)
    );

    integer x, y, image;
    initial begin
        repeat (4) @(negedge clk);
        reset = 0;
        @(negedge clk);
        // Seed a scene during blanking. game_tb covers how the round reaches it.
        dut.world.mode = 2;
        dut.world.frame = 1217;
        dut.world.seconds_left = 10;
        dut.world.score_hundreds = 8;
        dut.world.elite_hp = 9;
        dut.world.enemy_on = 3;
        dut.world.kind[0] = 2;
        dut.world.ex[0] = 160;
        dut.world.ey[0] = 48;
        dut.world.kind[1] = 1;
        dut.world.ex[1] = 92;
        dut.world.ey[1] = 110;
        dut.world.shot_on[0] = 1;
        dut.world.bx[0] = 160;
        dut.world.by[0] = 158;
        dut.world.shot_on[12] = 1;
        dut.world.bx[12] = 157;
        dut.world.by[12] = 115;
        wait (dut.x == 0 && dut.y == 0);
        repeat (3) @(negedge clk);
        image = $fopen("build/elite.ppm", "w");
        if (!image) $fatal(1, "Create build/ before running the test");
        $fwrite(image, "P3\n320 240\n15\n");
        for (y = 0; y < 480; y = y + 1) begin
            for (x = 0; x < 800; x = x + 1) begin
                if (!x[0] && !y[0] && x < 640) begin
                    if (^rgb === 1'bx) $fatal(1, "Unknown pixel in elite scene");
                    $fwrite(image, "%0d %0d %0d\n", rgb[11:8], rgb[7:4], rgb[3:0]);
                end
                if (x == 224 && y == 12 && rgb != 12'hf76)
                    $fatal(1, "Elite health bar missing");
                if (x == 320 && y == 128 && rgb != 12'hfd7)
                    $fatal(1, "Elite warning sweep missing, rgb=%h", rgb);
                @(negedge clk);
            end
        end
        $fclose(image);
        if (late) $fatal(1, "Late line in elite scene");
        $display("Elite scene: health bar, warning scan, all lines ready");
        $finish;
    end
endmodule
