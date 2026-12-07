module game_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset = 1, frame_tick = 0, action = 0;
    reg signed [7:0] axis_x = 0, axis_y = 0;
    wire [2:0] mode;
    wire [1:0] lives;
    wire [6:0] score;
    wire [7:0] player_x;
    wire [4:0] seconds_left, dash_left;
    wire [7:0] cooldown;
    wire [10:0] frame;
    wire [3:0] elite_hp;
    wire event_elite;
    integer elite_arrivals = 0;
    always @(posedge clk)
        if (event_elite) elite_arrivals <= elite_arrivals + 1;
    game dut (.clk(clk), .reset(reset), .frame_tick(frame_tick), .action(action),
              .axis_x(axis_x), .axis_y(axis_y), .mode(mode), .lives(lives),
              .score_hundreds(score), .player_x(player_x), .seconds_left(seconds_left),
              .dash_left(dash_left), .cooldown(cooldown), .frame(frame), .elite_hp(elite_hp), .event_elite(event_elite));

    task automatic tick(input bit pressed);
        @(negedge clk);
        action = pressed;
        frame_tick = 1;
        @(negedge clk);
        frame_tick = 0;
        action = 0;
        repeat (85) @(negedge clk);
    endtask

    task automatic new_round;
        axis_x = 0;
        axis_y = 0;
        tick(1);
        if (mode != 1 || seconds_left != 3 || lives != 3 || score != 0 || frame != 0)
            $fatal(1, "Invalid opening state");
        repeat (180) tick(0);
        if (mode != 2 || seconds_left != 30 || player_x != 160)
            $fatal(1, "Countdown failed");
    endtask

    integer round, n;
    reg [6:0] previous_score;
    initial begin
        repeat (3) @(negedge clk);
        reset = 0;
        for (round = 0; round < 2; round = round + 1) begin
            new_round();
            repeat (100) tick(0);
            if (score != 1 || lives != 3)
                $fatal(1, "Opening scout did not award exactly 100 points");
            axis_x = 127;
            tick(0);
            if (player_x != 162)
                $fatal(1, "Movement failed");
            tick(1);
            if (player_x != 167 || dash_left != 14 || cooldown != 150)
                $fatal(1, "Dash did not start");
            repeat (14) tick(0);
            if (player_x != 230 || dash_left != 0)
                $fatal(1, "Dash duration is incorrect");
            for (n = 0; mode == 2 && n < 1800; n = n + 1)
                tick(0);
            if (mode != 3 || frame != 1800 || seconds_left != 0 || lives == 0)
                $fatal(1, "Timed clear failed: mode=%0d frame=%0d lives=%0d", mode, frame, lives);
            if (elite_arrivals != round + 1 || elite_hp != 12)
                $fatal(1, "Elite entry or full starting health missing");
            if (round == 0)
                previous_score = score;
            else if (previous_score != score)
                $fatal(1, "Replay score changed");
        end
        $display("Two identical 30 second clears, score=%0d, lives=%0d", score * 100, lives);

        new_round();
        while (frame < 1201 && mode == 2) begin
            axis_x = player_x < 247 ? 127 : 0;
            tick(0);
        end
        if (mode != 2 || dut.wave_index != 19)
            $fatal(1, "Round ended before the elite arrived");
        // Verify the ordinary collision path can destroy the elite and end the round.
        while (mode == 2 && frame < 1799) begin
            axis_y = -127;
            for (n = 0; n < 6; n = n + 1)
                if (dut.enemy_on[n] && dut.kind[n] == 2)
                    axis_x = player_x + 3 < dut.ex[n] ? 127 :
                             player_x > dut.ex[n] + 3 ? -127 : 0;
            tick(cooldown == 0 && dut.player_hit);
        end
        if (mode != 3 || frame >= 1800 || !dut.elite_down || elite_hp != 0 || elite_arrivals != 3)
            $fatal(1, "Elite clear failed: mode=%0d frame=%0d lives=%0d", mode, frame, lives);
        $display("Elite clear at frame %0d, score=%0d", frame, score * 100);
        new_round();
        axis_x = 64;
        repeat (4) tick(0);
        if (player_x != 165)
            $fatal(1, "Half-scale tilt should move five pixels in four frames");
        $finish;
    end
endmodule
