module starbreak_video (
    input wire clk, reset, action, mute,
    input wire signed [7:0] axis_x, axis_y,
    output wire frame_tick,
    output reg hs, vs,
    output reg [11:0] rgb,
    output wire [2:0] mode,
    output wire [1:0] lives,
    output wire line_late, audio_pwm
);
    wire [9:0] x, y;
    wire active, hsync, vsync;
    video_timing timing (
        .clk(clk), .reset(reset), .x(x), .y(y), .active(active),
        .hsync(hsync), .vsync(vsync), .frame_tick(frame_tick)
    );

    wire [1:0] animation;
    wire [4:0] seconds_left, dash_left;
    wire [6:0] score_hundreds;
    wire [7:0] cooldown, player_x, player_y;
    wire player_visible;
    wire [5:0] enemy_on;
    wire [47:0] enemy_x, enemy_y;
    wire [11:0] enemy_kind;
    wire [23:0] shot_on;
    wire [191:0] shot_x, shot_y;
    wire [10:0] frame;
    wire [3:0] elite_hp, elite_flash;
    wire event_dash, event_hit, event_kill, event_elite;

    game world (
        .clk(clk), .reset(reset), .frame_tick(frame_tick), .action(action),
        .axis_x(axis_x), .axis_y(axis_y), .mode(mode), .lives(lives),
        .animation(animation), .seconds_left(seconds_left), .score_hundreds(score_hundreds),
        .cooldown(cooldown), .dash_left(dash_left), .player_visible(player_visible),
        .player_x(player_x), .player_y(player_y), .enemy_on(enemy_on),
        .enemy_x(enemy_x), .enemy_y(enemy_y), .enemy_kind(enemy_kind),
        .shot_on(shot_on), .shot_x(shot_x), .shot_y(shot_y), .frame(frame),
        .elite_hp(elite_hp), .elite_flash(elite_flash),
        .event_dash(event_dash), .event_hit(event_hit), .event_kill(event_kill), .event_elite(event_elite)
    );

    starbreak_audio audio (
        .clk(clk), .reset(reset), .mute(mute), .playing(mode == 2),
        .event_dash(event_dash), .event_hit(event_hit), .event_kill(event_kill),
        .event_elite(event_elite), .pwm(audio_pwm)
    );

    // Game state settles during vertical blanking, before the first line is rendered.
    // Prepare each following logical row while its predecessor is scanned twice.
    wire start_line = x == 0 && (y == 523 || (y < 478 && !y[0]));
    wire [7:0] next_line = y == 523 ? 8'd0 : y[8:1] + 1'b1;
    wire [3:0] scene_pixel;
    line_renderer renderer (
        .clk(clk), .reset(reset), .start_line(start_line), .next_line(next_line),
        .read_x(x[9:1]), .read_bank(y[1]), .frame(frame), .animation(animation), .elite_flash(elite_flash),
        .player_visible(player_visible), .player_x(player_x), .player_y(player_y),
        .dash_left(dash_left), .enemy_on(enemy_on), .enemy_x(enemy_x),
        .enemy_y(enemy_y), .enemy_kind(enemy_kind), .shot_on(shot_on),
        .shot_x(shot_x), .shot_y(shot_y), .pixel(scene_pixel), .late(line_late)
    );

    reg [8:0] display_x;
    reg [7:0] display_y;
    reg display_active, display_hs, display_vs;
    always @(posedge clk) begin
        display_x <= x[9:1];
        display_y <= y[8:1];
        display_active <= active;
        display_hs <= hsync;
        display_vs <= vsync;
    end

    wire [3:0] display_index;
    hud overlay (
        .x(display_x), .y(display_y), .background(scene_pixel), .mode(mode),
        .lives(lives), .seconds_left(seconds_left), .score_hundreds(score_hundreds),
        .cooldown(cooldown), .frame(frame), .elite_hp(elite_hp), .color(display_index)
    );

    function automatic [11:0] palette(input [3:0] index, input warm);
        case (index)
            0: palette = 12'h000;
            1: palette = warm ? 12'h211 : 12'h113;
            2: palette = 12'h225;
            3: palette = warm ? 12'h853 : 12'h347;
            4: palette = 12'h4be;
            5: palette = 12'h7ef;
            6: palette = 12'h64a;
            7: palette = 12'hb65;
            8: palette = 12'hfd7;
            9: palette = 12'hdef;
            10: palette = 12'hf76;
            11: palette = 12'h89b;
            12: palette = 12'h78c;
            13: palette = 12'hbad;
            14: palette = 12'hfa7;
            15: palette = 12'hfff;
        endcase
    endfunction

    always @(posedge clk) begin
        hs <= reset || display_hs;
        vs <= reset || display_vs;
        rgb <= !reset && display_active ? palette(display_index, frame >= 1201) : 12'h000;
    end
endmodule
