`timescale 1ns / 1ps
// Speaker path: 32 KB FIFO of unsigned 8-bit samples at 15944 Hz (about 2 s),
// played as I2S (MAX98357A) and as PWM (RC filter + analog amplifier such as PAM8403).
// The I2S clocks are the microphone's: BCLK = sck, LRC = ws.
module audio_out (
    input  wire       clk,
    input  wire       rst,
    input  wire       flush,     // drop everything queued
    input  wire       wr,
    input  wire [7:0] wdata,
    input  wire       sck,
    input  wire       ws,
    input  wire [1:0] volume,    // 0 = 1/8 ... 3 = full
    output reg        i2s_din,
    output reg        pwm,
    output reg        playing
);
    reg [7:0]  mem [0:32767];
    reg [15:0] wptr, rptr;
    reg [7:0]  q;
    wire       empty = (wptr == rptr);
    wire       full  = (wptr - rptr) == 16'h8000;

    always @(posedge clk) begin
        if (wr && !full) mem[wptr[14:0]] <= wdata;
        q <= mem[rptr[14:0]];
    end

    reg sck_p, ws_p;
    reg [4:0]  slot;
    reg signed [15:0] sample;
    wire sck_fall = sck_p & ~sck;
    wire signed [15:0] next = {~q[7], q[6:0], 8'd0};

    always @(posedge clk) begin
        sck_p <= sck;
        if (rst || flush) begin
            wptr <= 0; rptr <= 0; sample <= 0; playing <= 1'b0;
            slot <= 0; ws_p <= 1'b0; i2s_din <= 1'b0;
        end else begin
            if (wr && !full) wptr <= wptr + 16'd1;
            if (sck_fall) begin
                ws_p <= ws;
                if (ws != ws_p) begin
                    slot    <= 5'd0;          // I2S delay bit
                    i2s_din <= 1'b0;
                    if (!ws) begin            // new frame: fetch one sample
                        playing <= ~empty;
                        if (!empty) begin
                            sample <= next >>> (2'd3 - volume);
                            rptr   <= rptr + 16'd1;
                        end else sample <= 16'sd0;
                    end
                end else begin
                    if (slot != 5'd31) slot <= slot + 5'd1;
                    i2s_din <= (slot < 5'd16) ? sample[5'd15 - slot] : 1'b0;
                end
            end
        end
    end

    reg [7:0] pcnt;
    always @(posedge clk) begin
        pcnt <= rst ? 8'd0 : pcnt + 8'd1;
        pwm  <= pcnt < {~sample[15], sample[14:8]};
    end
endmodule
