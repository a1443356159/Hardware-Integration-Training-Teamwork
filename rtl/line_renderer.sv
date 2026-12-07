module line_renderer #(
    parameter SPRITE_ROM = "assets/sprites.mem"
) (
    input wire clk, reset, start_line,
    input wire [7:0] next_line,
    input wire [8:0] read_x,
    input wire read_bank,
    input wire [10:0] frame,
    input wire [3:0] elite_flash,
    input wire [1:0] animation,
    input wire player_visible,
    input wire [7:0] player_x, player_y,
    input wire [4:0] dash_left,
    input wire [5:0] enemy_on,
    input wire [47:0] enemy_x, enemy_y,
    input wire [11:0] enemy_kind,
    input wire [23:0] shot_on,
    input wire [191:0] shot_x, shot_y,
    output reg [3:0] pixel,
    output reg late
);
    localparam IDLE = 0, BACKGROUND = 1, SPRITE_CHECK = 2, FETCH = 3, PAINT = 4,
               SHOT_CHECK = 5, SHOT_PAINT = 6;
    reg [2:0] state;
    reg [7:0] line;
    reg [8:0] column;
    reg [4:0] object_index, sprite_column;
    reg [1:0] shot_column;

    (* rom_style = "block" *) reg [3:0] sprites [0:16383];
    (* ram_style = "block" *) reg [3:0] line_buffer [0:1023];
    reg [3:0] ink;
    initial $readmemh(SPRITE_ROM, sprites);

    wire use_player = object_index == 6;
    wire [7:0] cx = use_player ? player_x : enemy_x[object_index*8+:8];
    wire [7:0] cy = use_player ? player_y : enemy_y[object_index*8+:8];
    wire [1:0] kind = use_player ? 2'd0 : enemy_kind[object_index*2+:2] + 2'd1;
    wire signed [9:0] sprite_row = $signed({2'b00, line}) - $signed({2'b00, cy}) + 10'sd16;
    wire signed [9:0] sprite_x = $signed({2'b00, cx}) + $signed({5'b0, sprite_column}) - 10'sd16;

    wire hostile = object_index >= 12;
    wire [7:0] bullet_x = shot_x[object_index*8+:8];
    wire [7:0] bullet_y = shot_y[object_index*8+:8];
    wire signed [9:0] bullet_row = $signed({2'b00, line}) - $signed({2'b00, bullet_y});
    wire signed [9:0] bullet_column = $signed({2'b00, bullet_x}) +
                                      $signed({8'b0, shot_column}) - 10'sd1;

    wire [7:0] scroll = line - frame[7:0];
    wire [7:0] star_x = (scroll ^ (scroll << 3) ^ (scroll >> 2));
    wire dash_trail = dash_left != 0 &&
                      {1'b0, line} > {1'b0, player_y} + 9'd8 &&
                      {1'b0, line} < {1'b0, player_y} + 9'd30 &&
                      column >= {1'b0, player_x} - 9'd2 &&
                      column <= {1'b0, player_x} + 9'd2;
    wire [10:0] warning_frame = frame - 11'd1201;
    wire scan_warning = frame >= 1201 && frame < 1249 &&
                        {3'b000, line} >= (warning_frame << 2) &&
                        {3'b000, line} < (warning_frame << 2) + 11'd2;
    reg write_enable;
    reg [8:0] write_x;
    reg [3:0] write_ink;
    always @* begin
        write_enable = 0;
        write_x = column;
        write_ink = 1;
        case (state)
            BACKGROUND: begin
                write_enable = 1;
                if (column == 59 || column == 260)
                    write_ink = 3;
                else if (column < 60 || column > 259)
                    write_ink = 2;
                else if (scan_warning)
                    write_ink = 8;
                else if (dash_trail)
                    write_ink = line[2] ? 4'h4 : 4'h5;
                else if ((column == 9'd64 || column == 9'd255) && scroll[4:0] < 8)
                    write_ink = 4;
                else if (column == 9'd65 + {2'b00, star_x[6:0]} && scroll[1:0] == 0)
                    write_ink = 3;
                else if (column == 9'd121 + {2'b00, star_x[7:1]} && scroll[2:0] == 1)
                    write_ink = 11;
            end
            PAINT: begin
                write_enable = ink != 0 && sprite_x >= 60 && sprite_x < 260;
                write_x = sprite_x[8:0];
                write_ink = ink;
                if (kind == 3 && elite_flash != 0 && (ink == 14 || ink == 10))
                    write_ink = 15;
            end
            SHOT_PAINT: begin
                write_enable = bullet_column >= 60 && bullet_column < 260;
                write_x = bullet_column[8:0];
                write_ink = hostile ? 4'd10 : 4'd5;
            end
            default: ;
        endcase
    end

    always @(posedge clk) begin
        pixel <= line_buffer[{read_bank, read_x}];
        if (write_enable && !reset)
            line_buffer[{line[0], write_x}] <= write_ink;
        if (state == FETCH)
            ink <= sprites[{kind, animation, sprite_row[4:0], sprite_column}];
    end

    always @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            late <= 0;
            line <= 0;
            column <= 0;
            object_index <= 0;
            sprite_column <= 0;
            shot_column <= 0;
        end else if (start_line) begin
            late <= late || state != IDLE;
            line <= next_line;
            column <= 0;
            state <= BACKGROUND;
        end else begin
            case (state)
                BACKGROUND: if (column == 319) begin
                    object_index <= 0;
                    state <= SPRITE_CHECK;
                end else
                    column <= column + 1'b1;
                SPRITE_CHECK: begin
                    if ((use_player ? player_visible : enemy_on[object_index]) &&
                        sprite_row >= 0 && sprite_row < 32) begin
                        sprite_column <= 0;
                        state <= FETCH;
                    end else if (use_player) begin
                        object_index <= 0;
                        state <= SHOT_CHECK;
                    end else
                        object_index <= object_index + 1'b1;
                end
                FETCH: state <= PAINT;
                PAINT: if (sprite_column == 31) begin
                    if (use_player) begin
                        object_index <= 0;
                        state <= SHOT_CHECK;
                    end else begin
                        object_index <= object_index + 1'b1;
                        state <= SPRITE_CHECK;
                    end
                end else begin
                    sprite_column <= sprite_column + 1'b1;
                    state <= FETCH;
                end
                SHOT_CHECK: begin
                    if (shot_on[object_index] && ((hostile && bullet_row >= -2 && bullet_row <= 2) ||
                                                   (!hostile && bullet_row >= -3 && bullet_row <= 3))) begin
                        shot_column <= hostile && bullet_row >= -1 && bullet_row <= 1 ? 0 : 1;
                        state <= SHOT_PAINT;
                    end else if (object_index == 23)
                        state <= IDLE;
                    else
                        object_index <= object_index + 1'b1;
                end
                SHOT_PAINT: begin
                    if (hostile && bullet_row >= -1 && bullet_row <= 1 && shot_column < 2)
                        shot_column <= shot_column + 1'b1;
                    else if (object_index == 23)
                        state <= IDLE;
                    else begin
                        object_index <= object_index + 1'b1;
                        state <= SHOT_CHECK;
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
