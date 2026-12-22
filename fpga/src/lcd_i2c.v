`timescale 1ns / 1ps
// LCD1602 behind a PCF8574 I2C backpack (P0=RS, P1=RW, P2=E, P3=backlight, P7..P4=D7..D4).
// Tries address 0x27, then 0x3F, until one of them answers.
// text[255:248] is the first character of line 1; text[7:0] is the last of line 2.
module lcd_i2c #(
    parameter integer QUARTER = 250,      // clk cycles per quarter SCL period (100 kHz)
    parameter integer MS      = 100_000   // clk cycles per millisecond
) (
    input  wire         clk,
    input  wire         rst,
    input  wire [255:0] text,
    input  wire         refresh,   // pulse: redraw with the current text
    output reg          ok,        // backpack answered
    inout  wire         scl,
    inout  wire         sda
);
    // ---------------- I2C single-byte write: START addr ACK data ACK STOP ----------
    reg        scl_low, sda_low;
    assign scl = scl_low ? 1'b0 : 1'bz;
    assign sda = sda_low ? 1'b0 : 1'bz;

    localparam [1:0] I_IDLE = 2'd0, I_START = 2'd1, I_BITS = 2'd2, I_STOP = 2'd3;
    reg [1:0]  istate;
    reg [1:0]  q;
    reg [15:0] qcnt;
    reg [4:0]  nbit;
    reg [17:0] frame;
    reg        i2c_go, i2c_done, nack;
    reg [6:0]  addr;
    reg [7:0]  i2c_data;
    wire       tick = (qcnt == QUARTER - 1);

    always @(posedge clk) begin
        i2c_done <= 1'b0;
        if (rst) begin
            istate <= I_IDLE; q <= 0; qcnt <= 0; nbit <= 0; frame <= 0;
            scl_low <= 1'b0; sda_low <= 1'b0; nack <= 1'b0;
        end else if (istate == I_IDLE) begin
            qcnt <= 0; q <= 0; nbit <= 0;
            if (i2c_go) begin
                frame  <= {addr, 1'b0, 1'b1, i2c_data, 1'b1};
                nack   <= 1'b0;
                istate <= I_START;
            end
        end else if (!tick) begin
            qcnt <= qcnt + 16'd1;
        end else begin
            qcnt <= 0;
            q    <= q + 2'd1;
            case (istate)
                I_START: begin
                    if (q == 2'd0) sda_low <= 1'b1;
                    if (q == 2'd1) begin scl_low <= 1'b1; istate <= I_BITS; q <= 0; end
                end
                I_BITS: case (q)
                    2'd0: sda_low <= ~frame[17];
                    2'd1: scl_low <= 1'b0;
                    2'd2: if ((nbit == 5'd8 || nbit == 5'd17) && sda !== 1'b0) nack <= 1'b1;
                    2'd3: begin
                        scl_low <= 1'b1;
                        frame   <= {frame[16:0], 1'b1};
                        nbit    <= nbit + 5'd1;
                        if (nbit == 5'd17) istate <= I_STOP;
                    end
                endcase
                I_STOP: case (q)
                    2'd0: sda_low <= 1'b1;
                    2'd1: scl_low <= 1'b0;
                    2'd2: sda_low <= 1'b0;
                    2'd3: begin istate <= I_IDLE; i2c_done <= 1'b1; end
                endcase
                default: istate <= I_IDLE;
            endcase
        end
    end

    // ---------------- HD44780 sequencer ----------
    localparam [2:0] S_WAIT = 3'd0, S_PROBE = 3'd1, S_PROBE_W = 3'd2, S_LOAD = 3'd3,
                     S_SEND = 3'd4, S_SEND_W = 3'd5, S_DELAY = 3'd6, S_IDLE = 3'd7;
    reg [2:0]  state, after;
    reg [31:0] dly;
    reg        writing;       // 0 = init table, 1 = screen update
    reg [5:0]  step;
    reg [1:0]  part;          // 0: hi E=1, 1: hi E=0, 2: lo E=1, 3: lo E=0
    reg        dirty;
    reg        nibble_only, rs;
    reg [7:0]  value;
    reg [3:0]  wait_ms;
    wire [3:0] nib = part[1] ? value[3:0] : value[7:4];

    wire [5:0] cidx = (step <= 6'd16) ? step - 6'd1 : step - 6'd2;   // character 0..31
    wire [7:0] ch   = text[(31 - cidx[4:0]) * 8 +: 8];

    always @(posedge clk) begin
        i2c_go <= 1'b0;
        if (rst) begin
            state <= S_DELAY; after <= S_PROBE; dly <= 50 * MS;
            writing <= 1'b0; step <= 0; part <= 0; dirty <= 1'b1; ok <= 1'b0;
            addr <= 7'h27; i2c_data <= 8'h08;
            nibble_only <= 1'b0; rs <= 1'b0; value <= 0; wait_ms <= 0;
        end else begin
            case (state)
                S_PROBE: begin
                    i2c_data <= 8'h08;           // backlight on, E low
                    i2c_go   <= 1'b1;
                    state    <= S_PROBE_W;
                end
                S_PROBE_W: if (i2c_done) begin
                    if (nack) begin
                        addr  <= (addr == 7'h27) ? 7'h3F : 7'h27;
                        ok    <= 1'b0;
                        dly   <= 100 * MS;
                        after <= S_PROBE;
                        state <= S_DELAY;
                    end else begin
                        ok <= 1'b1; writing <= 1'b0; step <= 0; state <= S_LOAD;
                    end
                end
                S_LOAD: begin
                    part <= 0; rs <= 1'b0; nibble_only <= 1'b0; wait_ms <= 0;
                    state <= S_SEND;
                    if (!writing) begin
                        case (step)
                            6'd0: begin value <= 8'h30; nibble_only <= 1'b1; wait_ms <= 4'd5; end
                            6'd1: begin value <= 8'h30; nibble_only <= 1'b1; wait_ms <= 4'd5; end
                            6'd2: begin value <= 8'h30; nibble_only <= 1'b1; wait_ms <= 4'd1; end
                            6'd3: begin value <= 8'h20; nibble_only <= 1'b1; wait_ms <= 4'd1; end
                            6'd4: value <= 8'h28;                        // 4-bit, 2 lines
                            6'd5: value <= 8'h08;                        // display off
                            6'd6: begin value <= 8'h01; wait_ms <= 4'd2; end   // clear
                            6'd7: value <= 8'h06;                        // entry mode
                            6'd8: value <= 8'h0C;                        // display on
                            default: begin writing <= 1'b1; step <= 0; state <= S_IDLE; end
                        endcase
                    end else begin
                        if (step == 6'd0)       value <= 8'h80;          // line 1
                        else if (step == 6'd17) value <= 8'hC0;          // line 2
                        else if (step <= 6'd33) begin value <= ch; rs <= 1'b1; end
                        else state <= S_IDLE;
                    end
                end
                S_SEND: begin
                    i2c_data <= {nib, 1'b1, ~part[0], 1'b0, rs};
                    i2c_go   <= 1'b1;
                    state    <= S_SEND_W;
                end
                S_SEND_W: if (i2c_done) begin
                    if (nack) begin                       // LCD unplugged: start over
                        ok <= 1'b0; dirty <= 1'b1; dly <= 100 * MS;
                        after <= S_PROBE; state <= S_DELAY;
                    end else if (part == (nibble_only ? 2'd1 : 2'd3)) begin
                        step <= step + 6'd1;
                        if (wait_ms != 0) begin
                            dly <= wait_ms * MS; after <= S_LOAD; state <= S_DELAY;
                        end else state <= S_LOAD;
                    end else begin
                        part <= part + 2'd1; state <= S_SEND;
                    end
                end
                S_DELAY: if (dly == 0) state <= after; else dly <= dly - 32'd1;
                S_IDLE: if (dirty) begin
                    dirty <= 1'b0; writing <= 1'b1; step <= 0; state <= S_LOAD;
                end
                default: state <= S_PROBE;
            endcase
            if (refresh) dirty <= 1'b1;
        end
    end
endmodule
