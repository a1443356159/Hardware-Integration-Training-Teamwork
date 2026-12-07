module buttons #(
    parameter SAMPLE_CYCLES = 25200
) (
    input wire clk, reset,
    input wire [4:0] raw,
    input wire frame_tick,
    output reg [4:0] levels,
    output reg action
);
    (* ASYNC_REG = "TRUE" *) reg [4:0] sync_first, sync_last;
    reg [$clog2(SAMPLE_CYCLES+1)-1:0] sample_count;
    reg [2:0] mismatch [0:4];
    integer i;

    always @(posedge clk) begin
        sync_first <= raw;
        sync_last <= sync_first;
        if (reset) begin
            levels <= 0;
            action <= 0;
            sample_count <= 0;
            for (i = 0; i < 5; i = i + 1)
                mismatch[i] <= 0;
        end else begin
            if (frame_tick)
                action <= 0;
            if (sample_count == SAMPLE_CYCLES-1) begin
                sample_count <= 0;
                for (i = 0; i < 5; i = i + 1) begin
                    if (sync_last[i] == levels[i]) begin
                        mismatch[i] <= 0;
                    end else if (mismatch[i] == 4) begin
                        mismatch[i] <= 0;
                        levels[i] <= sync_last[i];
                        if (i == 4 && sync_last[i])
                            action <= 1;
                    end else begin
                        mismatch[i] <= mismatch[i] + 1'b1;
                    end
                end
            end else begin
                sample_count <= sample_count + 1'b1;
            end
        end
    end
endmodule
