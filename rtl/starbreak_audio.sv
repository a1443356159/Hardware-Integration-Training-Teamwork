module starbreak_audio #(
    parameter SAMPLE_CYCLES = 2100,
    parameter MUSIC_ROM = "assets/flight_music.mem",
    parameter EFFECTS_ROM = "assets/flight_effects.mem"
) (
    input wire clk, reset, mute, playing,
    input wire event_dash, event_hit, event_kill, event_elite,
    output reg pwm
);
    localparam MUSIC_SAMPLES = 360000;
    localparam [2:0] DASH = 1, KILL = 2, HIT = 3, ELITE = 4;
    wire [2:0] new_effect = event_elite ? ELITE : event_hit ? HIT :
                            event_kill ? KILL : event_dash ? DASH : 3'd0;

    (* rom_style = "block" *) reg [7:0] music_rom [0:MUSIC_SAMPLES-1];
    (* rom_style = "block" *) reg [7:0] effects_rom [0:16383];
    initial begin
        $readmemh(MUSIC_ROM, music_rom);
        $readmemh(EFFECTS_ROM, effects_rom);
    end

    reg [$clog2(SAMPLE_CYCLES+1)-1:0] sample_clock;
    wire sample_tick = sample_clock == SAMPLE_CYCLES-1;
    reg [18:0] music_address;
    reg [7:0] music_level;
    reg [13:0] effect_address, effect_end;
    reg [2:0] effect;

    reg [7:0] music_data, effect_data;
    always @(posedge clk) begin
        music_data <= music_rom[music_address];
        effect_data <= effects_rom[effect_address];
    end

    wire signed [8:0] music_sample = $signed({1'b0, music_data}) - 9'sd128;
    wire signed [8:0] effect_sample = effect == 0 ? 9'sd0 :
                                      $signed({1'b0, effect_data}) - 9'sd128;
    wire signed [16:0] faded_music = music_sample * $signed({1'b0, music_level});
    wire signed [9:0] mixed = 10'sd128 + (faded_music >>> 7) + effect_sample;
    wire [7:0] target_duty = mixed < 0 ? 8'd0 : mixed > 255 ? 8'd255 : mixed[7:0];
    reg [7:0] pwm_count, duty;

    always @(posedge clk) begin
        if (reset) begin
            sample_clock <= 0;
            music_address <= 0;
            music_level <= 0;
            effect_address <= 0;
            effect_end <= 0;
            effect <= 0;
            pwm_count <= 0;
            duty <= 128;
            pwm <= 0;
        end else begin
            sample_clock <= sample_tick ? 0 : sample_clock + 1'b1;
            if (sample_tick) begin
                if (playing && music_level != 128)
                    music_level <= music_level + 1'b1;
                else if (!playing && music_level != 0)
                    music_level <= music_level - 1'b1;

                if (playing || music_level != 0) begin
                    if (music_address < MUSIC_SAMPLES-1)
                        music_address <= music_address + 1'b1;
                end else
                    music_address <= 0;
            end

            // Shared sample slices, in the same order as the HTML sound clips.
            if (new_effect != 0 && new_effect >= effect) begin
                effect <= new_effect;
                case (new_effect)
                    DASH: begin effect_address <= 0;    effect_end <= 2047;  end
                    KILL: begin effect_address <= 2048; effect_end <= 5119;  end
                    HIT: begin effect_address <= 5120;  effect_end <= 9215;  end
                    ELITE: begin effect_address <= 9216; effect_end <= 16383; end
                    default: effect <= 0;
                endcase
            end else if (sample_tick && effect != 0) begin
                if (effect_address == effect_end)
                    effect <= 0;
                else
                    effect_address <= effect_address + 1'b1;
            end

            pwm_count <= pwm_count + 1'b1;
            if (pwm_count == 255)
                duty <= target_duty;
            pwm <= !mute && pwm_count < duty;
        end
    end
endmodule
