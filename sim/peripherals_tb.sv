module peripherals_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset = 1, mute = 0, recenter = 0;
    wire sclk, cs_n, mosi, online, valid, calibrated, shake, pwm;
    reg miso = 0;
    reg ready = 1;
    reg signed [15:0] sensor_x = 270, sensor_y = -145;
    wire signed [11:0] sx, sy;
    wire signed [7:0] ax, ay;

    adxl362 #(.HALF_SPI(4), .STARTUP_CYCLES(20), .POLL_CYCLES(20), .POLL_LIMIT(3)) sensor (
        .clk(clk), .reset(reset), .miso(miso), .sclk(sclk), .cs_n(cs_n), .mosi(mosi),
        .online(online), .valid(valid), .sample_x(sx), .sample_y(sy)
    );
    tilt_input tilt (
        .clk(clk), .reset(reset), .enabled(1'b1), .recenter(recenter),
        .online(online), .sample_valid(valid), .sample_x(sx), .sample_y(sy),
        .axis_x(ax), .axis_y(ay), .calibrated(calibrated), .shake(shake)
    );

    reg [47:0] request = 0;
    reg [31:0] response;
    integer bit_count = 0, initialization = 0, observed_shakes = 0;
    always @(negedge cs_n) begin
        bit_count = 0;
        request = 0;
        response = 0;
        miso = 0;
    end
    always @(posedge sclk) begin
        request = {request[46:0], mosi};
        bit_count = bit_count + 1;
        if (bit_count == 16) begin
            case (request[15:0])
                16'h0b00: response = 32'had000000;
                16'h0b0b: response = ready ? 32'h01000000 : 0;
                16'h0b0e: response = {sensor_x[7:0], sensor_x[15:8],
                                       sensor_y[7:0], sensor_y[15:8]};
                default: response = 0;
            endcase
        end
    end
    always @(negedge sclk)
        if (bit_count >= 16 && bit_count < 48)
            miso = response[47-bit_count];

    always @(posedge cs_n) begin
        if (bit_count == 24) begin
            case (request[23:0])
                24'h0a1f52: initialization = 1;
                24'h0a2d02: begin
                    if (initialization != 1)
                        $fatal(1, "MEASURE before reset");
                    initialization = 2;
                end
                default: ;
            endcase
        end
    end
    always @(posedge clk)
        if (shake) observed_shakes <= observed_shakes + 1;

    reg playing = 0, event_elite = 0, event_kill = 0;
    starbreak_audio #(.SAMPLE_CYCLES(8)) audio (
        .clk(clk), .reset(reset), .mute(mute), .playing(playing),
        .event_dash(1'b0), .event_hit(1'b0), .event_kill(event_kill),
        .event_elite(event_elite), .pwm(pwm)
    );

    task automatic sample(input signed [15:0] x_value);
        @(negedge clk);
        sensor_y = x_value;
        @(posedge valid);
        repeat (2) @(negedge clk);
    endtask

    integer pwm_high, pwm_low;
    initial begin
        repeat (5) @(negedge clk);
        reset = 0;
        wait (calibrated);
        @(negedge clk);
        if (sx != 270 || sy != -145 || ax != 0 || ay != 0 || initialization != 2)
            $fatal(1, "Signed SPI burst or center calibration failed");

        repeat (32) sample(-300);
        if (ax < 20 || ax > 40 || ay != 0 || observed_shakes != 0)
            $fatal(1, "Proportional tilt failed or held tilt registered as shake");
        repeat (32) sample(-145);
        // Board orientation: sensor Y controls screen X, sensor X controls screen Y.
        sensor_x = 430;
        repeat (32) sample(-145);
        if (ax != 0 || ay < 20 || ay > 40)
            $fatal(1, "Swapped Y mapping failed or leaked into X");
        sensor_x = 270;
        repeat (32) sample(-145);
        sample(-550);
        sample(300);
        sample(-550);
        sample(300);
        repeat (2) @(negedge clk);
        if (observed_shakes != 1)
            $fatal(1, "Double shake should emit exactly one event, got %0d", observed_shakes);

        ready = 0;
        wait (!online);
        repeat (2) @(negedge clk);
        if (calibrated || ax != 0 || ay != 0)
            $fatal(1, "Missing sample recovery failed");
        ready = 1;
        wait (calibrated);
        @(negedge clk);
        recenter = 1;
        @(negedge clk);
        recenter = 0;
        if (calibrated)
            $fatal(1, "Recenter did not clear calibration");
        $display("ADXL362: SPI startup, signed bursts, recenter, proportional motion and double shake");

        playing = 1;
        repeat (4000) @(negedge clk);
        if (audio.music_address != 500 || audio.music_level != 128 ||
            (^audio.music_data === 1'bx) || audio.music_data == 128)
            $fatal(1, "PCM timing, sample fetch, or fade-in failed");
        event_elite = 1;
        @(negedge clk);
        event_elite = 0;
        event_kill = 1;
        @(negedge clk);
        event_kill = 0;
        if (audio.effect_address < 9216 || audio.effect_end != 16383 || audio.effect != 4)
            $fatal(1, "Elite alert did not select its clip or retain priority");
        pwm_high = 0;
        pwm_low = 0;
        repeat (1024) begin
            @(negedge clk);
            if (pwm) pwm_high++; else pwm_low++;
        end
        if (pwm_high == 0 || pwm_low == 0)
            $fatal(1, "PWM did not toggle");
        repeat (8*7168) @(negedge clk);
        if (audio.effect != 0)
            $fatal(1, "Alert sample playback did not end");
        playing = 0;
        repeat (8*129) @(negedge clk);
        if (audio.music_address != 0 || audio.music_level != 0)
            $fatal(1, "Music did not fade and reset after round");
        mute = 1;
        repeat (512) begin
            @(negedge clk);
            if (pwm !== 0)
                $fatal(1, "Mute did not silence PWM");
        end
        $display("Audio: PCM sample cadence, fade, alert priority, clip end and mute");
        $finish;
    end

    initial begin
        #3000000;
        $fatal(1, "Peripheral simulation timed out");
    end
endmodule
