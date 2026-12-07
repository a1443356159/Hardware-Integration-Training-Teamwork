module adxl362 #(
    parameter HALF_SPI = 13,
    parameter STARTUP_CYCLES = 50400,
    parameter POLL_CYCLES = 50400,
    parameter POLL_LIMIT = 50
) (
    input wire clk, reset, miso,
    output wire sclk, mosi, cs_n,
    output reg valid, online,
    output reg signed [11:0] sample_x, sample_y
);
    localparam BOOT = 0, SOFT_RESET = 1, ID_CHECK = 2, MEASURE = 3,
               POLL = 4, READ_AXES = 5;
    reg [2:0] state;
    localparam WAIT_MAX = STARTUP_CYCLES > POLL_CYCLES ? STARTUP_CYCLES : POLL_CYCLES;
    reg [$clog2(WAIT_MAX+1)-1:0] wait_count;
    reg [$clog2(POLL_LIMIT+1)-1:0] empty_polls;
    reg launched;
    wire [47:0] reply;
    wire done;
    reg [47:0] command;
    always @* begin
        case (state)
            SOFT_RESET: command = 48'h0a1f52000000;
            ID_CHECK:   command = 48'h0b0000000000;
            MEASURE:    command = 48'h0a2d02000000;
            POLL:       command = 48'h0b0b00000000;
            READ_AXES:  command = 48'h0b0e00000000;
            default:    command = 0;
        endcase
    end

    wire begin_transfer = state != BOOT && !launched && wait_count == 0;
    adxl_spi #(.HALF_SPI(HALF_SPI)) spi (
        .clk(clk), .reset(reset), .start(begin_transfer), .miso(miso),
        .command(command), .bits(state == READ_AXES ? 6'd48 : 6'd24),
        .sclk(sclk), .cs_n(cs_n), .mosi(mosi), .reply(reply), .done(done)
    );

    always @(posedge clk) begin
        valid <= 0;
        if (reset) begin
            state <= BOOT;
            wait_count <= STARTUP_CYCLES;
            empty_polls <= 0;
            launched <= 0;
            online <= 0;
            sample_x <= 0;
            sample_y <= 0;
        end else if (wait_count != 0) begin
            wait_count <= wait_count - 1'b1;
        end else if (begin_transfer) begin
            launched <= 1;
        end else if (done) begin
            launched <= 0;
            case (state)
                SOFT_RESET: begin
                    wait_count <= STARTUP_CYCLES;
                    state <= ID_CHECK;
                end
                ID_CHECK: begin
                    state <= reply[7:0] == 8'had ? MEASURE : SOFT_RESET;
                    if (reply[7:0] != 8'had)
                        wait_count <= STARTUP_CYCLES;
                end
                MEASURE: begin
                    wait_count <= POLL_CYCLES;
                    empty_polls <= 0;
                    state <= POLL;
                end
                POLL: begin
                    if (reply[7] || (!reply[0] && empty_polls == POLL_LIMIT)) begin
                        online <= 0;
                        state <= SOFT_RESET;
                    end else if (reply[0]) begin
                        state <= READ_AXES;
                    end else begin
                        empty_polls <= empty_polls + 1'b1;
                        wait_count <= POLL_CYCLES;
                    end
                end
                READ_AXES: begin
                    // The sensor sends each signed 12-bit axis low byte first.
                    sample_x <= {reply[19:16], reply[31:24]};
                    sample_y <= {reply[3:0], reply[15:8]};
                    valid <= 1;
                    online <= 1;
                    empty_polls <= 0;
                    wait_count <= POLL_CYCLES;
                    state <= POLL;
                end
                default: state <= SOFT_RESET;
            endcase
        end else if (state == BOOT) begin
            state <= SOFT_RESET;
        end
    end
endmodule

module adxl_spi #(parameter HALF_SPI = 13) (
    input wire clk, reset, start, miso,
    input wire [47:0] command,
    input wire [5:0] bits,
    output reg sclk, cs_n,
    output wire mosi,
    output reg [47:0] reply,
    output reg done
);
    (* ASYNC_REG = "TRUE" *) reg miso_first, miso_last;
    always @(posedge clk) begin
        miso_first <= miso;
        miso_last <= miso_first;
    end

    reg [47:0] tx_shift;
    reg [$clog2(HALF_SPI+1)-1:0] divider;
    reg [5:0] bits_left;
    assign mosi = !cs_n && tx_shift[47];

    always @(posedge clk) begin
        done <= 0;
        if (reset) begin
            sclk <= 0;
            cs_n <= 1;
            divider <= 0;
            bits_left <= 0;
            tx_shift <= 0;
            reply <= 0;
        end else if (start && cs_n) begin
            cs_n <= 0;
            tx_shift <= command;
            bits_left <= bits;
            divider <= HALF_SPI-1;
            reply <= 0;
        end else if (!cs_n) begin
            if (divider != 0) begin
                divider <= divider - 1'b1;
            end else begin
                divider <= HALF_SPI-1;
                if (sclk) begin
                    sclk <= 0;
                    tx_shift <= tx_shift << 1;
                end else if (bits_left != 0) begin
                    sclk <= 1;
                    reply <= {reply[46:0], miso_last};
                    bits_left <= bits_left - 1'b1;
                end else begin
                    cs_n <= 1;
                    done <= 1;
                end
            end
        end
    end
endmodule
