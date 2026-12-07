module hud (
    input wire [8:0] x,
    input wire [7:0] y,
    input wire [3:0] background,
    input wire [2:0] mode,
    input wire [1:0] lives,
    input wire [4:0] seconds_left,
    input wire [6:0] score_hundreds,
    input wire [7:0] cooldown,
    input wire [10:0] frame,
    input wire [3:0] elite_hp,
    output wire [3:0] color
);
    function automatic [34:0] glyph(input [7:0] character);
        case (character)
            "0": glyph = 35'h3a33ae62e;
            "1": glyph = 35'h11842108e;
            "2": glyph = 35'h3a211111f;
            "3": glyph = 35'h78217043e;
            "4": glyph = 35'h08ca97c42;
            "5": glyph = 35'h7e10f043e;
            "6": glyph = 35'h3a10f462e;
            "7": glyph = 35'h7c2222108;
            "8": glyph = 35'h3a317462e;
            "9": glyph = 35'h3a317842e;
            "A": glyph = 35'h3a31fc631;
            "B": glyph = 35'h7a31f463e;
            "C": glyph = 35'h3a308422e;
            "D": glyph = 35'h7a318c63e;
            "E": glyph = 35'h7e10f421f;
            "F": glyph = 35'h7e10f4210;
            "G": glyph = 35'h3a30bc62e;
            "H": glyph = 35'h4631fc631;
            "I": glyph = 35'h38842108e;
            "K": glyph = 35'h4654c5251;
            "L": glyph = 35'h42108421f;
            "M": glyph = 35'h4775ac631;
            "N": glyph = 35'h47359c631;
            "O": glyph = 35'h3a318c62e;
            "P": glyph = 35'h7a31f4210;
            "R": glyph = 35'h7a31f5251;
            "S": glyph = 35'h3e107043e;
            "T": glyph = 35'h7c8421084;
            "U": glyph = 35'h46318c62e;
            "V": glyph = 35'h46318c544;
            "W": glyph = 35'h4631ad6aa;
            "Y": glyph = 35'h462a21084;
            default: glyph = 0;
        endcase
    endfunction

    function automatic [7:0] digit(input [6:0] value);
        digit = 8'h30 + {4'b0, value[3:0]};
    endfunction

    wire [7:0] time_hi = digit({2'b0, seconds_left} / 7'd10);
    wire [7:0] time_lo = digit({2'b0, seconds_left} % 7'd10);
    wire [7:0] score_hi = digit(score_hundreds / 7'd10);
    wire [7:0] score_lo = digit(score_hundreds % 7'd10);
    wire [7:0] wave_digit = frame < 480 ? "1" : frame < 1200 ? "2" : "3";
    wire [7:0] remaining_charge = 8'd150 - cooldown;

    wire [8:0] elite_bar = {5'b0, elite_hp} << 3;
    reg [3:0] panel;
    reg [111:0] label;
    reg [8:0] left_edge;
    reg [7:0] top_edge;
    reg double_size;
    reg [3:0] ink;

    always @* begin
        label = 0;
        left_edge = 0;
        top_edge = 0;
        double_size = 0;
        ink = 9;
        panel = background;

        if (x < 59) begin
            if (y >= 25 && y < 32) begin
                label = "LIVES";
                left_edge = 14;
                top_edge = 25;
                ink = 11;
            end else if (y >= 40 && y < 46) begin
                if ((x >= 11 && x < 19) || (x >= 25 && x < 33) || (x >= 39 && x < 47))
                    panel = ((lives >= 1 && x < 19) ||
                             (lives >= 2 && x < 33 && x >= 25) ||
                             (lives >= 3 && x >= 39)) ? 5 : 3;
            end else if (y >= 76 && y < 83) begin
                label = "WAVE";
                left_edge = 17;
                top_edge = 76;
                ink = 11;
            end else if (y >= 89 && y < 103) begin
                label = {104'b0, wave_digit};
                left_edge = 24;
                top_edge = 89;
                double_size = 1;
            end else if (y >= 154 && y < 161) begin
                label = "DASH";
                left_edge = 17;
                top_edge = 154;
                ink = 11;
            end else if (y >= 168 && y < 174 && x >= 10 && x < 48) begin
                panel = cooldown == 0 || x - 9'd10 < {3'b0, remaining_charge[7:2]} ? 5 : 3;
            end
        end else if (x > 260) begin
            if (y >= 25 && y < 32) begin
                label = "SCORE";
                left_edge = 275;
                top_edge = 25;
                ink = 11;
            end else if (y >= 39 && y < 53) begin
                label = {80'b0, score_hi, score_lo, "00"};
                left_edge = 267;
                top_edge = 39;
                double_size = 1;
            end else if (y >= 76 && y < 83) begin
                label = "TIME";
                left_edge = 279;
                top_edge = 76;
                ink = 11;
            end else if (y >= 89 && y < 103) begin
                label = {96'b0, time_hi, time_lo};
                left_edge = 279;
                top_edge = 89;
                double_size = 1;
                ink = 5;
            end
        end else if (elite_hp != 0 && mode == 2 && x >= 111 && x < 209 && y >= 5 && y < 11) begin
            if (x == 111 || x == 208 || y == 5 || y == 10)
                panel = 8;
            else
                panel = x - 9'd112 < elite_bar ? 10 : 2;
        end else if (mode == 2 && frame >= 1201 && frame < 1249 && y >= 14 && y < 21 &&
                     x >= 128 && x < 192) begin
            label = "ELITE ALERT";
            left_edge = 128;
            top_edge = 14;
            ink = 8;
        end else if (mode != 2 && x >= 70 && x < 250 && y >= 78 && y < 148) begin
            panel = y == 78 || y == 147 || x == 70 || x == 249 ? 4 : 2;
            if (y >= 91 && y < 105) begin
                case (mode)
                    0: begin label = "STARBREAK"; left_edge = 107; end
                    1: begin label = {104'b0, time_lo}; left_edge = 155; end
                    3: begin label = "STAGE CLEAR"; left_edge = 95; end
                    default: begin label = "GAME OVER"; left_edge = 107; end
                endcase
                top_edge = 91;
                double_size = 1;
                ink = mode == 4 ? 10 : 5;
            end else if (y >= 119 && y < 126) begin
                label = mode == 1 ? "GET READY" : "PRESS CENTER";
                left_edge = mode == 1 ? 134 : 125;
                top_edge = 119;
            end
        end
    end

    wire [8:0] offset_x = x - left_edge;
    wire [7:0] offset_y = y - top_edge;
    wire [8:0] font_x = double_size ? offset_x >> 1 : offset_x;
    wire [7:0] font_y = double_size ? offset_y >> 1 : offset_y;
    wire [8:0] character_index = font_x / 9'd6;
    wire [2:0] glyph_x = 3'(font_x % 9'd6);
    // Short right-aligned strings leave zero bytes before the first character.
    reg [3:0] leading;
    integer i;
    always @* begin
        leading = 13;
        for (i = 0; i < 14; i = i + 1)
            if (label[i*8+:8] != 0)
                leading = 4'(13-i);
    end
    wire [8:0] label_index = character_index + {5'b0, leading};
    wire [7:0] selected = label[(13-label_index[3:0])*8+:8];
    wire [34:0] shape = glyph(selected);
    wire [5:0] bit_index = 6'd34 - ({3'b0, font_y[2:0]} * 6'd5) - {3'b0, glyph_x};

    wire text_pixel = x >= left_edge && y >= top_edge && label_index < 14 &&
                      glyph_x < 5 && font_y < 7 && shape[bit_index];
    assign color = text_pixel ? ink : panel;
endmodule
