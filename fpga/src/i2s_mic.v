`timescale 1ns / 1ps
// I2S master for one INMP441 (L/R = GND, left channel).
// SCK = 100 MHz / (2*HALF) = 1.02 MHz, sample rate = SCK/64 = 15944 Hz.
module i2s_mic #(
    parameter integer HALF = 49
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        sd,
    output reg         sck,
    output wire        ws,
    output reg  [23:0] sample,
    output reg         valid
);
    reg [7:0]  div;
    reg [5:0]  bit_cnt;
    reg [23:0] shift;
    reg        sd_s1, sd_s2;

    assign ws = bit_cnt[5];   // low = left channel

    always @(posedge clk) begin
        sd_s1 <= sd;
        sd_s2 <= sd_s1;
        valid <= 1'b0;
        if (rst) begin
            div     <= 8'd0;
            sck     <= 1'b0;
            bit_cnt <= 6'd0;
            shift   <= 24'd0;
            sample  <= 24'd0;
        end else if (div == HALF - 1) begin
            div <= 8'd0;
            sck <= ~sck;
            if (!sck) begin
                // rising edge: bit 0 is the I2S delay slot, bits 1..24 are MSB..LSB
                if (bit_cnt >= 6'd1 && bit_cnt <= 6'd24)
                    shift <= {shift[22:0], sd_s2};
                if (bit_cnt == 6'd25) begin
                    sample <= shift;
                    valid  <= 1'b1;
                end
            end else begin
                bit_cnt <= bit_cnt + 6'd1;   // falling edge
            end
        end else begin
            div <= div + 8'd1;
        end
    end
endmodule
