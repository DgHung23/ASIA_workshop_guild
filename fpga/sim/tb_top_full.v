`timescale 1ns / 1ps
module tb_top_full;
    reg clk = 0; always #5 clk = ~clk;
    reg btnC = 0, btnU = 0, RsRx = 1;
    wire RsTx, sck, ws, lr, scl, sda;
    wire bclk, lrc, din;
    wire [15:0] led;
    reg sd_drv = 1'bz;
    wire sd = sd_drv;
    pulldown(sd); pullup(scl); pullup(sda);

    top_full #(.DEBOUNCE_MAX(100), .LCD_QUARTER(5), .LCD_MS(100)) dut (
        .clk(clk), .btnC(btnC), .btnU(btnU), .RsRx(RsRx), .RsTx(RsTx),
        .mic_sck(sck), .mic_ws(ws), .mic_lr(lr), .mic_sd(sd),
        .lcd_scl(scl), .lcd_sda(sda), .led(led), .sw(2'd3),
        .spk_lrc(lrc), .spk_bclk(bclk), .spk_din(din));


    // ---- MAX98357A model: collect the words that are not silence ----
    // Also checks what the datasheet asks for: 64 BCLK per frame, LRC inside the 16 kHz
    // range (15.2 to 16.8 kHz), and here the same word on both channels.
    reg lrc_p = 0; integer slot = 0, got_n = 0; reg [15:0] word, left_word; reg [7:0] got_a [0:1023];
    integer errors = 0, frames = 0, bclks = 0;
    real t_frame = 0, period;
    always @(posedge bclk) begin
        if (lrc != lrc_p) slot = 0; else slot = slot + 1;
        if (lrc_p && !lrc) begin                  // a new frame starts
            period = $realtime - t_frame; t_frame = $realtime;
            if (frames > 1 && (bclks != 64 || period < 59524 || period > 65789)) begin
                errors = errors + 1;
                if (errors < 10) $display("FAIL i2s clocks: %0d BCLK, frame %0.0f ns", bclks, period);
            end
            frames = frames + 1; bclks = 0;
        end
        bclks = bclks + 1;
        lrc_p = lrc;
        if (slot >= 1 && slot <= 16) word = {word[14:0], din};
        if (slot == 16) begin
            if (!lrc) begin
                left_word = word;
                if (word != 0) begin got_a[got_n] = {~word[15], word[14:8]}; got_n = got_n + 1; end
            end else if (frames > 1 && word !== left_word) begin
                errors = errors + 1;
                if (errors < 10) $display("FAIL right channel %h, left %h", word, left_word);
            end
        end
    end
    function [7:0] pat(input integer k);   // never 0x80, which is silence
        pat = (k % 100) + 1;
    endfunction

    // ---- INMP441 model: ramp with large steps so saturation is exercised ----
    reg signed [23:0] mic_word = 0;
    reg ws_prev = 1; integer bc = 0, frame = 0;
    reg signed [15:0] expected [0:4095];
    integer ne = 0;
    function signed [13:0] expect14(input signed [23:0] w);
        integer a;
        begin
            a = w >>> 6;
            if (a > 32767) a = 32767;
            if (a < -32768) a = -32768;
            expect14 = a >>> 2;
        end
    endfunction
    always @(negedge sck) begin
        #1;
        if (ws_prev && !ws) begin
            bc = 0; frame = frame + 1;
            mic_word = (frame % 2) ? 24'sh012345 + frame * 24'sh001111
                                   : -(24'sh012345 + frame * 24'sh011111);
        end else bc = bc + 1;
        ws_prev = ws;
        sd_drv = (!ws && bc >= 1 && bc <= 24) ? mic_word[24 - bc] : 1'bz;
    end
    always @(posedge dut.mic_valid) begin
        #1;
        if (frame > 1 && dut.mic_sample !== mic_word) begin
            errors = errors + 1;
            if (errors < 5) $display("FAIL i2s got %h want %h", dut.mic_sample, mic_word);
        end
        if (dut.state == 2'd1) begin expected[ne] = expect14(mic_word); ne = ne + 1; end
    end

    // ---- PC side UART receiver ----
    reg [7:0] b; reg [6:0] hi; reg have_hi = 0;
    integer i, nr = 0, ns = 0, nk = 0, na = 0;
    reg signed [13:0] got;
    always begin
        @(negedge RsTx);
        #1500; for (i = 0; i < 8; i = i + 1) begin b[i] = RsTx; #1000; end
        if (have_hi) begin
            have_hi = 0; got = {hi, b[6:0]};
            if (b[7] !== 0 || got !== expected[na][13:0]) begin
                errors = errors + 1;
                if (errors < 10) $display("FAIL audio %0d got %0d want %0d", na, got, expected[na]);
            end
            na = na + 1;
        end else if (b[7]) begin hi = b[6:0]; have_hi = 1; end
        else if (b == "R") nr = nr + 1;
        else if (b == "S") ns = ns + 1;
        else if (b == "K") nk = nk + 1;
        else begin errors = errors + 1; $display("FAIL unexpected byte %h", b); end
    end

    task send(input [7:0] c);
        integer k;
        begin
            RsRx = 0; #1000;
            for (k = 0; k < 8; k = k + 1) begin RsRx = c[k]; #1000; end
            RsRx = 1; #1000;
        end
    endtask

    // ---- PCF8574 + HD44780 model, answers only at 0x3F ----
    reg [7:0] sh; integer nb = 0, byteno = 0;
    reg mine = 0, ack = 0, active = 0;
    assign sda = ack ? 1'b0 : 1'bz;
    reg [7:0] port = 0, hi_n, ddram [0:127];
    integer nibbles = 0, addr_c = 0; reg half = 0;
    always @(negedge sda) if (scl === 1'b1) begin active = 1; nb = 0; byteno = 0; end
    always @(posedge sda) if (scl === 1'b1) active = 0;
    always @(posedge scl) if (active) begin       // one block: simulators order two differently
        if (nb < 8) sh = {sh[6:0], sda === 1'b1};
        nb = nb + 1;
    end
    always @(negedge scl) if (active) begin
        if (nb == 8) begin
            if (byteno == 0) mine = (sh == {7'h3F, 1'b0});
            else if (mine) lcd_port(sh);
            ack = mine;
        end else if (nb == 9) begin ack = 0; nb = 0; byteno = byteno + 1; end
    end
    task lcd_port(input [7:0] v);
        reg [7:0] full;
        begin
            if (port[2] && !v[2]) begin          // falling E latches a nibble
                nibbles = nibbles + 1;
                if (nibbles > 4) begin           // first four are single-nibble init
                    if (!half) begin hi_n = port; half = 1; end
                    else begin
                        half = 0; full = {hi_n[7:4], port[7:4]};
                        if (port[0]) begin ddram[addr_c] = full; addr_c = addr_c + 1; end
                        else if (full[7]) addr_c = full[6:0];
                    end
                end
            end
            port = v;
        end
    endtask

    function [127:0] line(input integer base);
        integer k;
        begin
            for (k = 0; k < 16; k = k + 1) line[(15 - k) * 8 +: 8] = ddram[base + k];
        end
    endfunction
    task check(input [127:0] l1, input [127:0] l2);
        begin
            $display("LCD |%s| |%s|", line(0), line(64));
            if (line(0) !== l1 || line(64) !== l2) begin errors = errors + 1; $display("FAIL screen"); end
        end
    endtask

    integer j;
    reg [8*24-1:0] msg = "Hello from the FPGA test";
    initial begin
        #2_000_000;  check("  VoiceBridge   ", "Hold BTNU & talk");
        btnU = 1;    #3_000_000; check("Recording...    ", "                ");
        btnU = 0;    #1_500_000; check("Translating...  ", "                ");
        for (j = 23; j >= 0; j = j - 1) send(msg[j*8 +: 8]);
        send(8'h0A); #1_500_000; check("Hello from the F", "PGA test        ");
        // two audio chunks with a text page between them
        send(8'h02); send(8'd0); send(8'd200);
        for (j = 0; j < 200; j = j + 1) send(pat(j));
        send("O"); send("K"); send(8'h0A);
        send(8'h02); send(8'd1); send(8'd44);
        for (j = 200; j < 500; j = j + 1) send(pat(j));
        #32_000_000; check("OK              ", "                ");
        if (got_n != 500) begin errors = errors + 1; $display("FAIL speaker count %0d", got_n); end
        for (j = 0; j < 500; j = j + 1) if (got_a[j] !== pat(j)) begin
            errors = errors + 1;
            if (errors < 10) $display("FAIL speaker %0d got %h want %h", j, got_a[j], pat(j));
        end
        $display("speaker samples=%0d", got_n);
        nk = nk - 1;
        $display("R=%0d S=%0d K=%0d audio=%0d expected=%0d led=%b", nr, ns, nk, na, ne, led);
        if (nr != 1 || ns != 1 || nk != 1 || na < 40 || ne - na > 1 || ne < na) errors = errors + 1;
        if (errors == 0) $display("TEST PASSED"); else $display("TEST FAILED: %0d errors", errors);
        $finish;
    end
endmodule
