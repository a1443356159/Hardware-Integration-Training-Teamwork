module game #(
    parameter WAVE_ROM = "assets/waves.mem"
) (
    input wire clk, reset, frame_tick, action,
    input wire signed [7:0] axis_x, axis_y,
    output reg [2:0] mode,
    output reg [1:0] lives, animation,
    output reg [4:0] seconds_left,
    output reg [6:0] score_hundreds,
    output reg [7:0] cooldown,
    output reg [4:0] dash_left,
    output wire player_visible,
    output wire [7:0] player_x, player_y,
    output reg [5:0] enemy_on,
    output wire [47:0] enemy_x, enemy_y,
    output wire [11:0] enemy_kind,
    output reg [23:0] shot_on,
    output wire [191:0] shot_x, shot_y,
    output reg [10:0] frame,
    output reg [3:0] elite_hp,
    output reg [3:0] elite_flash,
    output reg event_dash, event_hit, event_kill, event_elite
);
    localparam TITLE = 0, COUNTDOWN = 1, PLAY = 2, WIN = 3, LOSE = 4;
    localparam IDLE = 0, MOVE = 1, ENEMIES = 2, HITS = 3,
               HURT = 4, SPAWN = 5, FINISH = 6;

    reg [2:0] phase;
    reg [2:0] enemy_index;
    reg [3:0] bullet_index;
    reg [20:0] waves [0:31];
    reg [4:0] wave_index;
    wire [20:0] wave = waves[wave_index];
    initial $readmemh(WAVE_ROM, waves);

    reg [9:0] player_fx, player_fy;
    reg [1:0] facing, dash_direction;
    reg [5:0] second_tick, protection;
    reg [2:0] animation_tick;
    reg [3:0] shot_tick;
    reg [7:0] countdown;
    reg elite_down, dashing;

    reg [7:0] ex [0:5], ey [0:5];
    reg [1:0] kind [0:5];
    reg [3:0] hp [0:5];
    reg [6:0] fire_in [0:5];
    reg [5:0] leftward;
    reg [7:0] bx [0:23], by [0:23];

    assign player_x = player_fx[9:2];
    assign player_y = player_fy[9:2];
    assign player_visible = mode != PLAY || protection == 0 || !protection[2];

    genvar slot;
    generate
        for (slot = 0; slot < 6; slot = slot + 1) begin : enemy_ports
            assign enemy_x[slot*8+:8] = ex[slot];
            assign enemy_y[slot*8+:8] = ey[slot];
            assign enemy_kind[slot*2+:2] = kind[slot];
        end
        for (slot = 0; slot < 24; slot = slot + 1) begin : shot_ports
            assign shot_x[slot*8+:8] = bx[slot];
            assign shot_y[slot*8+:8] = by[slot];
        end
    endgenerate

    function automatic [9:0] clamp_position(
        input signed [11:0] position, input signed [11:0] minimum, maximum
    );
        if (position < minimum)
            clamp_position = minimum[9:0];
        else if (position > maximum)
            clamp_position = maximum[9:0];
        else
            clamp_position = position[9:0];
    endfunction

    wire signed [8:0] dx = {axis_x[7], axis_x};
    wire signed [8:0] dy = {axis_y[7], axis_y};
    wire [8:0] abs_x = dx < 0 ? -dx : dx;
    wire [8:0] abs_y = dy < 0 ? -dy : dy;
    wire [1:0] direction = abs_x >= abs_y ? (dx < 0 ? 2'd1 : 2'd0)
                                          : (dy < 0 ? 2'd3 : 2'd2);
    wire [1:0] travel = dash_left != 0 ? dash_direction : facing;
    wire new_dash = action && cooldown == 0;
    function automatic signed [11:0] tilt_step(
        input signed [8:0] axis, input [8:0] magnitude
    );
        // Full-scale 127 maps to ten quarter-pixels, as with the board buttons.
        reg [11:0] scaled;
        begin
            scaled = ({3'b000, magnitude} * 12'd5 + 12'd32) >> 6;
            tilt_step = axis < 0 ? -$signed(scaled) : $signed(scaled);
        end
    endfunction

    reg signed [11:0] step_x, step_y;
    always @* begin
        step_x = tilt_step(dx, abs_x);
        step_y = tilt_step(dy, abs_y);
        if (dash_left != 0 || new_dash) begin
            step_x = travel == 1 ? -12'sd18 : travel == 0 ? 12'sd18 : 12'sd0;
            step_y = travel == 3 ? -12'sd18 : travel == 2 ? 12'sd18 : 12'sd0;
        end
    end

    reg [2:0] free_enemy;
    reg [3:0] free_friendly, free_hostile;
    reg player_hit;
    integer i;
    function automatic signed [9:0] coord(input [7:0] value);
        coord = $signed({2'b00, value});
    endfunction

    function automatic near(
        input [7:0] first, second, input signed [9:0] limit
    );
        reg signed [9:0] gap;
        begin
            gap = coord(first) - coord(second);
            near = gap >= -limit && gap <= limit;
        end
    endfunction

    always @* begin
        free_enemy = 7;
        free_friendly = 15;
        free_hostile = 15;
        player_hit = 0;
        for (i = 5; i >= 0; i = i - 1) begin
            if (!enemy_on[i])
                free_enemy = i[2:0];
            if (enemy_on[i] && near(ex[i], player_x, 10'sd20)
                            && near(ey[i], player_y, 10'sd18))
                player_hit = 1;
        end
        for (i = 11; i >= 0; i = i - 1) begin
            if (!shot_on[i])
                free_friendly = i[3:0];
            if (!shot_on[i+12])
                free_hostile = i[3:0];
            if (!dashing && shot_on[i+12] && near(bx[i+12], player_x, 10'sd10)
                              && coord(by[i+12]) >= coord(player_y) - 10'sd10
                              && coord(by[i+12]) <= coord(player_y) + 10'sd13)
                player_hit = 1;
        end
    end

    wire [4:0] hostile_slot = 5'd12 + {1'b0, free_hostile};
    wire [1:0] current_kind = kind[enemy_index];
    wire signed [9:0] hit_y = coord(by[bullet_index]) - coord(ey[enemy_index]);
    integer k;
    always @(posedge clk) begin
        event_dash <= 0;
        event_hit <= 0;
        event_kill <= 0;
        event_elite <= 0;
        if (reset || (frame_tick && action && (mode == TITLE || mode == WIN || mode == LOSE))) begin
            mode <= reset ? TITLE : COUNTDOWN;
            phase <= IDLE;
            frame <= 0;
            wave_index <= 0;
            player_fx <= 10'd640;
            player_fy <= 10'd800;
            facing <= 3;
            dash_direction <= 3;
            dash_left <= 0;
            cooldown <= 0;
            protection <= 0;
            lives <= 3;
            score_hundreds <= 0;
            countdown <= 180;
            seconds_left <= reset ? 5'd30 : 5'd3;
            second_tick <= 0;
            animation_tick <= 0;
            animation <= 0;
            shot_tick <= 0;
            enemy_on <= 0;
            shot_on <= 0;
            elite_down <= 0;
            elite_hp <= 0;
            elite_flash <= 0;
            dashing <= 0;
            enemy_index <= 0;
            bullet_index <= 0;
        end else begin
            case (phase)
                IDLE: if (frame_tick) begin
                    if (mode == COUNTDOWN) begin
                        countdown <= countdown - 1'b1;
                        seconds_left <= countdown > 121 ? 5'd3 :
                                        countdown > 61 ? 5'd2 :
                                        countdown > 1 ? 5'd1 : 5'd30;
                        if (countdown == 1)
                            mode <= PLAY;
                    end else if (mode == PLAY) begin
                        player_fx <= clamp_position($signed({2'b00, player_fx}) + step_x, 288, 988);
                        player_fy <= clamp_position($signed({2'b00, player_fy}) + step_y, 488, 876);
                        if (axis_x != 0 || axis_y != 0)
                            facing <= direction;
                        if (elite_flash != 0)
                            elite_flash <= elite_flash - 1'b1;
                        dashing <= new_dash || dash_left != 0;
                        if (new_dash) begin
                            dash_direction <= travel;
                            event_dash <= 1;
                            dash_left <= 14;
                        end else if (dash_left != 0) begin
                            dash_left <= dash_left - 1'b1;
                        end
                        if (new_dash || cooldown != 0)
                            cooldown <= new_dash ? 8'd150 : cooldown - 1'b1;
                        if (protection != 0)
                            protection <= protection - 1'b1;
                        if (animation_tick == 5) begin
                            animation <= animation + 1'b1;
                            animation_tick <= 0;
                        end else
                            animation_tick <= animation_tick + 1'b1;
                        phase <= MOVE;
                    end else if (mode == TITLE) begin
                        seconds_left <= 30;
                    end
                end
                MOVE: begin
                    for (k = 0; k < 12; k = k + 1) begin
                        if (shot_on[k]) begin
                            if (by[k] <= 5)
                                shot_on[k] <= 0;
                            else
                                by[k] <= by[k] - 8'd5;
                        end
                        if (shot_on[k+12]) begin
                            if (by[k+12] >= 236)
                                shot_on[k+12] <= 0;
                            else
                                by[k+12] <= by[k+12] + 8'd3;
                        end
                    end
                    enemy_index <= 0;
                    phase <= ENEMIES;
                end
                ENEMIES: begin
                    if (enemy_on[enemy_index]) begin
                        if (ey[enemy_index] >= 235 && current_kind != 2) begin
                            enemy_on[enemy_index] <= 0;
                        end else begin
                            if (current_kind != 2 || ey[enemy_index] < 48)
                                ey[enemy_index] <= ey[enemy_index] + (current_kind == 0 ? 8'd2 : 8'd1);
                            if ((current_kind == 1 && frame[0]) ||
                                (current_kind == 2 && ey[enemy_index] >= 48)) begin
                                if (ex[enemy_index] <= (current_kind == 2 ? 90 : 78)) begin
                                    leftward[enemy_index] <= 0;
                                    ex[enemy_index] <= ex[enemy_index] + 1'b1;
                                end else if (ex[enemy_index] >= (current_kind == 2 ? 230 : 242)) begin
                                    leftward[enemy_index] <= 1;
                                    ex[enemy_index] <= ex[enemy_index] - 1'b1;
                                end else
                                    ex[enemy_index] <= leftward[enemy_index] ?
                                                   ex[enemy_index] - 1'b1 : ex[enemy_index] + 1'b1;
                            end
                            if (fire_in[enemy_index] != 0)
                                fire_in[enemy_index] <= fire_in[enemy_index] - 1'b1;
                            else if (free_hostile < 12 && ey[enemy_index] < 220) begin
                                shot_on[hostile_slot] <= 1;
                                bx[hostile_slot] <= ex[enemy_index];
                                by[hostile_slot] <= ey[enemy_index] + 8'd12;
                                fire_in[enemy_index] <= current_kind == 2 ? 7'd35 :
                                                        current_kind == 1 ? 7'd89 : 7'd119;
                            end
                        end
                    end
                    if (enemy_index == 5) begin
                        enemy_index <= 0;
                        bullet_index <= 0;
                        phase <= HITS;
                    end else
                        enemy_index <= enemy_index + 1'b1;
                end
                HITS: begin
                    if (enemy_on[enemy_index] && shot_on[bullet_index] &&
                        near(bx[bullet_index], ex[enemy_index], 10'sd12) &&
                        hit_y >= -10'sd17 && hit_y <= 10'sd12) begin
                        shot_on[bullet_index] <= 0;
                        hp[enemy_index] <= hp[enemy_index] - 1'b1;
                        if (current_kind == 2) begin
                            elite_hp <= hp[enemy_index] - 1'b1;
                            elite_flash <= 5;
                        end
                        if (hp[enemy_index] == 1) begin
                            enemy_on[enemy_index] <= 0;
                            event_kill <= 1;
                            score_hundreds <= score_hundreds + (current_kind == 2 ? 7'd5 :
                                                               current_kind == 1 ? 7'd2 : 7'd1);
                            if (current_kind == 2)
                                elite_down <= 1;
                        end
                    end
                    if (enemy_index == 5) begin
                        enemy_index <= 0;
                        if (bullet_index == 11)
                            phase <= HURT;
                        else
                            bullet_index <= bullet_index + 1'b1;
                    end else
                        enemy_index <= enemy_index + 1'b1;
                end
                HURT: begin
                    if (player_hit && protection == 0) begin
                        lives <= lives - 1'b1;
                        protection <= 60;
                        event_hit <= 1;
                    end
                    phase <= SPAWN;
                end
                SPAWN: begin
                    if (wave[20:10] <= frame && free_enemy < 6) begin
                        enemy_on[free_enemy] <= 1;
                        ex[free_enemy] <= wave[9:2];
                        ey[free_enemy] <= 16;
                        kind[free_enemy] <= wave[1:0];
                        hp[free_enemy] <= wave[1:0] == 2 ? 4'd12 :
                                          wave[1:0] == 1 ? 4'd2 : 4'd1;
                        if (wave[1:0] == 2) begin
                            elite_hp <= 12;
                            event_elite <= 1;
                        end
                        leftward[free_enemy] <= wave[2];
                        fire_in[free_enemy] <= wave[1:0] == 0 ? 7'd65 : 7'd40;
                        wave_index <= wave_index + 1'b1;
                    end
                    if (shot_tick == 0) begin
                        if (free_friendly < 12) begin
                            shot_on[free_friendly] <= 1;
                            bx[free_friendly] <= player_x;
                            by[free_friendly] <= player_y - 8'd13;
                        end
                        shot_tick <= 9;
                    end else
                        shot_tick <= shot_tick - 1'b1;
                    phase <= FINISH;
                end
                FINISH: begin
                    frame <= frame + 1'b1;
                    if (second_tick == 59) begin
                        seconds_left <= seconds_left - 1'b1;
                        second_tick <= 0;
                    end else
                        second_tick <= second_tick + 1'b1;
                    if (lives == 0)
                        mode <= LOSE;
                    else if (frame == 1799 || elite_down)
                        mode <= WIN;
                    phase <= IDLE;
                end
                default: phase <= IDLE;
            endcase
        end
    end
endmodule
