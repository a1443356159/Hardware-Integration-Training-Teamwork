module starbreak_top (
    input wire CLK100MHZ, CPU_RESETN,
    input wire BTNC, BTNU, BTND, BTNL, BTNR,
    input wire SW1, SW2, ACL_MISO,
    output wire ACL_MOSI, ACL_SCLK, ACL_CSN,
    output wire AUD_PWM, AUD_SD,
    output wire VGA_HS, VGA_VS,
    output wire [3:0] VGA_R, VGA_G, VGA_B,
    output wire [4:0] LED
);
    wire feedback_in, feedback_out, pixel_unbuffered, clk, locked;
    MMCME2_BASE #(
        .CLKIN1_PERIOD(10.0),
        .DIVCLK_DIVIDE(5),
        .CLKFBOUT_MULT_F(31.5),
        .CLKOUT0_DIVIDE_F(25.0)
    ) clock_generator (
        .CLKIN1(CLK100MHZ), .CLKFBIN(feedback_in), .CLKFBOUT(feedback_out),
        .CLKOUT0(pixel_unbuffered), .LOCKED(locked), .PWRDWN(1'b0), .RST(1'b0)
    );
    BUFG feedback_buffer (.I(feedback_out), .O(feedback_in));
    BUFG pixel_buffer (.I(pixel_unbuffered), .O(clk));

    wire reset_request = !locked || !CPU_RESETN;
    (* ASYNC_REG = "TRUE" *) reg [1:0] reset_pipe = 2'b11;
    always @(posedge clk or posedge reset_request) begin
        if (reset_request)
            reset_pipe <= 2'b11;
        else
            reset_pipe <= {reset_pipe[0], 1'b0};
    end
    wire reset = reset_pipe[1];

    wire [4:0] keys;
    wire center_action, frame_tick;
    buttons input_port (
        .clk(clk), .reset(reset), .raw({BTNC, BTND, BTNU, BTNR, BTNL}),
        .frame_tick(frame_tick), .levels(keys), .action(center_action)
    );
    (* ASYNC_REG = "TRUE" *) reg [1:0] sw_sync_first, sw_sync_last;
    always @(posedge clk) begin
        sw_sync_first <= {SW2, SW1};
        sw_sync_last <= sw_sync_first;
    end
    wire tilt_enabled = sw_sync_last[0];
    wire mute = sw_sync_last[1];

    wire online, fresh_sample, calibrated, shake;
    wire signed [11:0] sample_x, sample_y;
    adxl362 accelerometer (
        .clk(clk), .reset(reset), .miso(ACL_MISO),
        .mosi(ACL_MOSI), .sclk(ACL_SCLK), .cs_n(ACL_CSN),
        .online(online), .valid(fresh_sample), .sample_x(sample_x), .sample_y(sample_y)
    );

    wire [2:0] mode;
    wire use_tilt = tilt_enabled && online && calibrated;
    wire signed [7:0] tilt_x, tilt_y;
    tilt_input tilt (
        .clk(clk), .reset(reset), .enabled(tilt_enabled), .online(online),
        .recenter(frame_tick && center_action && (mode == 0 || mode >= 3)),
        .sample_valid(fresh_sample), .sample_x(sample_x), .sample_y(sample_y),
        .axis_x(tilt_x), .axis_y(tilt_y), .calibrated(calibrated), .shake(shake)
    );

    reg shake_pending;
    always @(posedge clk) begin
        if (reset || !use_tilt || mode != 2)
            shake_pending <= 0;
        else if (frame_tick)
            shake_pending <= 0;
        else if (shake)
            shake_pending <= 1;
    end
    wire action = center_action || (use_tilt && mode == 2 && (shake_pending || shake));
    wire signed [7:0] button_x = keys[1] == keys[0] ? 8'sd0 : keys[1] ? 8'sd127 : -8'sd127;
    wire signed [7:0] button_y = keys[3] == keys[2] ? 8'sd0 : keys[3] ? 8'sd127 : -8'sd127;
    wire signed [7:0] axis_x = use_tilt ? tilt_x : button_x;
    wire signed [7:0] axis_y = use_tilt ? tilt_y : button_y;
    wire [1:0] lives;
    wire line_late, audio_pwm;
    starbreak_video video (
        .clk(clk), .reset(reset), .action(action), .mute(mute), .axis_x(axis_x), .axis_y(axis_y),
        .frame_tick(frame_tick), .hs(VGA_HS), .vs(VGA_VS), .rgb({VGA_R, VGA_G, VGA_B}),
        .mode(mode), .lives(lives), .line_late(line_late), .audio_pwm(audio_pwm)
    );
    // The external analog pull-up supplies the high level.
    assign AUD_PWM = audio_pwm ? 1'bz : 1'b0;
    assign AUD_SD = !reset && !mute;
    assign LED = {use_tilt, line_late, lives >= 3, lives >= 2, lives >= 1};
endmodule
