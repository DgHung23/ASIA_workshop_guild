## Basys 3 - VoiceBridge full (INMP441 on Pmod JA, LCD1602 I2C on Pmod JB, MAX98357A on Pmod JC)
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]

set_property -dict { PACKAGE_PIN W5  IOSTANDARD LVCMOS33 } [get_ports clk]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk]

set_property -dict { PACKAGE_PIN U18 IOSTANDARD LVCMOS33 } [get_ports btnC]
set_property -dict { PACKAGE_PIN T18 IOSTANDARD LVCMOS33 } [get_ports btnU]
set_property -dict { PACKAGE_PIN B18 IOSTANDARD LVCMOS33 } [get_ports RsRx]
set_property -dict { PACKAGE_PIN A18 IOSTANDARD LVCMOS33 } [get_ports RsTx]

## INMP441 (Pmod JA, top row)
set_property -dict { PACKAGE_PIN J1  IOSTANDARD LVCMOS33 } [get_ports mic_sck]
set_property -dict { PACKAGE_PIN L2  IOSTANDARD LVCMOS33 } [get_ports mic_ws]
set_property -dict { PACKAGE_PIN J2  IOSTANDARD LVCMOS33 PULLDOWN TRUE } [get_ports mic_sd]
set_property -dict { PACKAGE_PIN G2  IOSTANDARD LVCMOS33 } [get_ports mic_lr]

## LCD1602 I2C (Pmod JB, top row)
set_property -dict { PACKAGE_PIN A14 IOSTANDARD LVCMOS33 PULLUP TRUE } [get_ports lcd_scl]
set_property -dict { PACKAGE_PIN A16 IOSTANDARD LVCMOS33 PULLUP TRUE } [get_ports lcd_sda]

## MAX98357A amplifier (Pmod JC, top row), same pin order as the module header:
## LRC = JC1, BCLK = JC2, DIN = JC3  (JC5 = common GND, Vin = +5 V from the trainer, never from the board; GAIN and SD not connected)
set_property -dict { PACKAGE_PIN K17 IOSTANDARD LVCMOS33 } [get_ports spk_lrc]
set_property -dict { PACKAGE_PIN M18 IOSTANDARD LVCMOS33 } [get_ports spk_bclk]
set_property -dict { PACKAGE_PIN N17 IOSTANDARD LVCMOS33 } [get_ports spk_din]

## Volume switches SW0, SW1
set_property -dict { PACKAGE_PIN V17 IOSTANDARD LVCMOS33 } [get_ports {sw[0]}]
set_property -dict { PACKAGE_PIN V16 IOSTANDARD LVCMOS33 } [get_ports {sw[1]}]

## LEDs
set_property -dict { PACKAGE_PIN U16  IOSTANDARD LVCMOS33 } [get_ports {led[0]}]
set_property -dict { PACKAGE_PIN E19  IOSTANDARD LVCMOS33 } [get_ports {led[1]}]
set_property -dict { PACKAGE_PIN U19  IOSTANDARD LVCMOS33 } [get_ports {led[2]}]
set_property -dict { PACKAGE_PIN V19  IOSTANDARD LVCMOS33 } [get_ports {led[3]}]
set_property -dict { PACKAGE_PIN W18  IOSTANDARD LVCMOS33 } [get_ports {led[4]}]
set_property -dict { PACKAGE_PIN U15  IOSTANDARD LVCMOS33 } [get_ports {led[5]}]
set_property -dict { PACKAGE_PIN U14  IOSTANDARD LVCMOS33 } [get_ports {led[6]}]
set_property -dict { PACKAGE_PIN V14  IOSTANDARD LVCMOS33 } [get_ports {led[7]}]
set_property -dict { PACKAGE_PIN V13  IOSTANDARD LVCMOS33 } [get_ports {led[8]}]
set_property -dict { PACKAGE_PIN V3   IOSTANDARD LVCMOS33 } [get_ports {led[9]}]
set_property -dict { PACKAGE_PIN W3   IOSTANDARD LVCMOS33 } [get_ports {led[10]}]
set_property -dict { PACKAGE_PIN U3   IOSTANDARD LVCMOS33 } [get_ports {led[11]}]
set_property -dict { PACKAGE_PIN P3   IOSTANDARD LVCMOS33 } [get_ports {led[12]}]
set_property -dict { PACKAGE_PIN N3   IOSTANDARD LVCMOS33 } [get_ports {led[13]}]
set_property -dict { PACKAGE_PIN P1   IOSTANDARD LVCMOS33 } [get_ports {led[14]}]
set_property -dict { PACKAGE_PIN L1   IOSTANDARD LVCMOS33 } [get_ports {led[15]}]
