`timescale 1ns / 1ps
// VoiceBridge full: hold btnU -> stream mic audio to PC; PC replies with text for the LCD.
//
// UART 1,000,000 baud 8N1.
//   FPGA -> PC : 'R' record start, audio sample pairs, 'S' record stop, 'K' text shown.
//                sample pair = {1, s[13:7]} {0, s[6:0]}   (14-bit signed, 15944 Hz)
//   PC -> FPGA : up to 32 printable ASCII characters then '\n' (LCD text), or
//                0x02 len_hi len_lo <len bytes> (speaker samples, unsigned 8-bit, 15944 Hz).
//
// Speaker: MAX98357A I2S amplifier on Pmod JC (JC1 LRC, JC2 BCLK, JC3 DIN).
//
// LEDs: 0 recording, 1 waiting for PC, 2 LCD found, 3 text received,
//       4 speaker playing, 15..8 mic level.  Switches 1..0 set the speaker volume.
module top_full #(
    parameter integer DEBOUNCE_MAX = 2_000_000,
    parameter integer LCD_QUARTER  = 250,
    parameter integer LCD_MS       = 100_000
) (
    input  wire        clk,
    input  wire        btnC,
    input  wire        btnU,
    input  wire        RsRx,
    output wire        RsTx,
    output wire        mic_sck,
    output wire        mic_ws,
    output wire        mic_lr,
    input  wire        mic_sd,
    inout  wire        lcd_scl,
    inout  wire        lcd_sda,
    input  wire [1:0]  sw,
    output wire        spk_lrc,
    output wire        spk_bclk,
    output wire        spk_din,
    output reg  [15:0] led
);
    localparam integer BAUD = 1_000_000;
    localparam [255:0] MSG_BOOT   = "  VoiceBridge   Hold BTNU & talk";
    localparam [255:0] MSG_RECORD = "Recording...                    ";
    localparam [255:0] MSG_WAIT   = "Translating...                  ";
    localparam [1:0] ST_IDLE = 2'd0, ST_RECORD = 2'd1, ST_WAIT = 2'd2, ST_DONE = 2'd3;

    assign mic_lr = 1'b0;    // left channel

    reg rst_s1 = 1'b1, rst = 1'b1;
    always @(posedge clk) begin
        rst_s1 <= btnC;
        rst    <= rst_s1;
    end

    // ---------------- button debounce ----------
    reg        b1, b2, clean, prev;
    reg [20:0] db;
    always @(posedge clk) begin
        if (rst) begin
            b1 <= 0; b2 <= 0; clean <= 0; prev <= 0; db <= 0;
        end else begin
            b1 <= btnU; b2 <= b1; prev <= clean;
            if (b2 == clean) db <= 0;
            else if (db == DEBOUNCE_MAX - 1) begin clean <= b2; db <= 0; end
            else db <= db + 21'd1;
        end
    end
    wire press   = clean & ~prev;
    wire release_ = ~clean & prev;

    // ---------------- microphone ----------
    wire [23:0] mic_sample;
    wire        mic_valid;
    i2s_mic u_mic (.clk(clk), .rst(rst), .sd(mic_sd), .sck(mic_sck), .ws(mic_ws),
                   .sample(mic_sample), .valid(mic_valid));

    // 4x gain on the top 16 bits, with saturation
    wire signed [23:0] s24 = mic_sample;
    wire signed [23:0] amp = s24 >>> 6;
    wire signed [15:0] s16 = (amp > 24'sd32767)  ? 16'sd32767 :
                             (amp < -24'sd32768) ? -16'sd32768 : amp[15:0];

    // level meter: peak over 512 samples (~32 ms)
    wire [15:0] mag = s16[15] ? ~s16 : s16;
    reg [15:0] peak, level;
    reg [8:0]  win;
    always @(posedge clk) begin
        if (rst) begin
            peak <= 0; level <= 0; win <= 0;
        end else if (mic_valid) begin
            win <= win + 9'd1;
            if (win == 9'h1FF) begin level <= peak; peak <= mag; end
            else if (mag > peak) peak <= mag;
        end
    end

    // ---------------- UART ----------
    wire [7:0] rx_data;
    wire       rx_valid;
    reg        tx_start;
    reg  [7:0] tx_data;
    wire       tx_busy;
    uart_rx #(.BAUD_RATE(BAUD)) u_rx (.clk(clk), .rst(rst), .rx(RsRx),
                                      .rx_data(rx_data), .rx_valid(rx_valid));
    uart_tx #(.BAUD_RATE(BAUD)) u_tx (.clk(clk), .rst(rst), .tx_start(tx_start),
                                      .tx_data(tx_data), .tx(RsTx), .tx_busy(tx_busy));

    // ---------------- speaker ----------
    reg [1:0]  audio_hdr;       // 0 none, 1 expect len_hi, 2 expect len_lo
    reg [15:0] audio_left;
    reg        audio_wr, flush;
    reg [7:0]  audio_byte;
    wire       playing;
    reg [1:0]  sw_s1, sw_s2;
    always @(posedge clk) begin sw_s1 <= sw; sw_s2 <= sw_s1; end
    assign spk_bclk = mic_sck;
    assign spk_lrc  = mic_ws;
    audio_out u_spk (.clk(clk), .rst(rst), .flush(flush), .wr(audio_wr), .wdata(audio_byte),
                     .sck(mic_sck), .ws(mic_ws), .volume(sw_s2), .i2s_din(spk_din),
                     .playing(playing));

    // ---------------- control ----------
    reg [1:0]   state;
    reg         want_r, want_s, want_k, lo_pend, smp_pend;
    reg [13:0]  smp;
    reg [6:0]   lo;
    reg [255:0] screen, incoming;
    reg [5:0]   count;
    reg         refresh;

    always @(posedge clk) begin
        tx_start <= 1'b0;
        refresh  <= 1'b0;
        audio_wr <= 1'b0;
        flush    <= 1'b0;
        if (rst) begin
            state <= ST_IDLE; screen <= MSG_BOOT; incoming <= {32{8'h20}}; count <= 0;
            want_r <= 0; want_s <= 0; want_k <= 0; lo_pend <= 0; smp_pend <= 0;
            smp <= 0; lo <= 0; tx_data <= 0; refresh <= 1'b1;
            audio_hdr <= 0; audio_left <= 0; audio_byte <= 0;
        end else begin
            if (state == ST_RECORD && mic_valid) begin
                smp <= s16[15:2];
                smp_pend <= 1'b1;
            end

            // transmit arbiter: a sample pair is never split
            if (!tx_busy && !tx_start) begin
                if (lo_pend) begin
                    tx_data <= {1'b0, lo}; tx_start <= 1'b1; lo_pend <= 1'b0;
                end else if (want_r) begin
                    tx_data <= "R"; tx_start <= 1'b1; want_r <= 1'b0;
                end else if (smp_pend) begin
                    tx_data <= {1'b1, smp[13:7]}; lo <= smp[6:0];
                    tx_start <= 1'b1; lo_pend <= 1'b1; smp_pend <= 1'b0;
                end else if (want_s) begin
                    tx_data <= "S"; tx_start <= 1'b1; want_s <= 1'b0;
                end else if (want_k) begin
                    tx_data <= "K"; tx_start <= 1'b1; want_k <= 1'b0;
                end
            end

            if (press && state != ST_RECORD) begin
                state <= ST_RECORD; want_r <= 1'b1; smp_pend <= 1'b0;
                screen <= MSG_RECORD; refresh <= 1'b1;
                count <= 0; incoming <= {32{8'h20}};
                flush <= 1'b1; audio_hdr <= 0; audio_left <= 0;
            end else if (release_ && state == ST_RECORD) begin
                state <= ST_WAIT; want_s <= 1'b1;
                screen <= MSG_WAIT; refresh <= 1'b1;
            end else if (rx_valid && state != ST_RECORD) begin
                if (audio_left != 0) begin
                    audio_wr <= 1'b1; audio_byte <= rx_data;
                    audio_left <= audio_left - 16'd1;
                end else if (audio_hdr == 2'd1) begin
                    audio_byte <= rx_data; audio_hdr <= 2'd2;
                end else if (audio_hdr == 2'd2) begin
                    // audio_left is still zero here, so the high byte is parked in audio_byte
                    audio_left <= {audio_byte, rx_data}; audio_hdr <= 2'd0;
                end else if (rx_data == 8'h02) begin
                    audio_hdr <= 2'd1;
                end else if (rx_data == 8'h0A) begin
                    screen <= incoming; refresh <= 1'b1;
                    incoming <= {32{8'h20}}; count <= 0;
                    want_k <= 1'b1; state <= ST_DONE;
                end else if (rx_data >= 8'h20 && rx_data < 8'h7F && count < 6'd32) begin
                    incoming[(31 - count[4:0]) * 8 +: 8] <= rx_data;
                    count <= count + 6'd1;
                end
            end
        end
    end

    // ---------------- LCD ----------
    wire lcd_ok;
    lcd_i2c #(.QUARTER(LCD_QUARTER), .MS(LCD_MS)) u_lcd (
        .clk(clk), .rst(rst), .text(screen), .refresh(refresh), .ok(lcd_ok),
        .scl(lcd_scl), .sda(lcd_sda));

    always @(posedge clk) begin
        led[0]   <= (state == ST_RECORD);
        led[1]   <= (state == ST_WAIT);
        led[2]   <= lcd_ok;
        led[3]   <= (state == ST_DONE);
        led[4]   <= playing;
        led[7:5] <= 3'd0;
        led[8]   <= level >= 16'd128;
        led[9]   <= level >= 16'd256;
        led[10]  <= level >= 16'd512;
        led[11]  <= level >= 16'd1024;
        led[12]  <= level >= 16'd2048;
        led[13]  <= level >= 16'd4096;
        led[14]  <= level >= 16'd8192;
        led[15]  <= level >= 16'd16384;
    end
endmodule
