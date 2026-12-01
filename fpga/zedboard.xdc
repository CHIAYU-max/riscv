# ZedBoard (XC7Z020-1CLG484), PL pins for fpga/rtl/zedboard_top.v.
# Pins and bank voltages from the ZedBoard master XDC (Avnet, in github.com/Digilent/digilent-xdc,
# Zedboard-Master.xdc); recheck against the board and its hardware user guide.
#   Bank 13 (GCLK) and bank 33 (LEDs) are fixed at 3.3 V.
#   Bank 34 (buttons) and bank 35 (switches) run at VADJ, set by jumper J18 (1.8 / 2.5 / 3.3 V); the master
#   XDC assumes 1.8 V. If J18 is set differently, change the two LVCMOS18 lines below to LVCMOS25 or LVCMOS33.

# Clock, GCLK (bank 13)
set_property -dict {PACKAGE_PIN Y9 IOSTANDARD LVCMOS33} [get_ports clk]
create_clock -name sys_clk -period 10.000 [get_ports clk]

# LEDs LD0..LD7 (bank 33)
set_property -dict {PACKAGE_PIN T22 IOSTANDARD LVCMOS33} [get_ports {led[0]}]
set_property -dict {PACKAGE_PIN T21 IOSTANDARD LVCMOS33} [get_ports {led[1]}]
set_property -dict {PACKAGE_PIN U22 IOSTANDARD LVCMOS33} [get_ports {led[2]}]
set_property -dict {PACKAGE_PIN U21 IOSTANDARD LVCMOS33} [get_ports {led[3]}]
set_property -dict {PACKAGE_PIN V22 IOSTANDARD LVCMOS33} [get_ports {led[4]}]
set_property -dict {PACKAGE_PIN W22 IOSTANDARD LVCMOS33} [get_ports {led[5]}]
set_property -dict {PACKAGE_PIN U19 IOSTANDARD LVCMOS33} [get_ports {led[6]}]
set_property -dict {PACKAGE_PIN U14 IOSTANDARD LVCMOS33} [get_ports {led[7]}]

# Switches SW0..SW7 (bank 35; SW7 is M15, corrected in the 2014 master XDC)
set_property PACKAGE_PIN F22 [get_ports {sw[0]}]
set_property PACKAGE_PIN G22 [get_ports {sw[1]}]
set_property PACKAGE_PIN H22 [get_ports {sw[2]}]
set_property PACKAGE_PIN F21 [get_ports {sw[3]}]
set_property PACKAGE_PIN H19 [get_ports {sw[4]}]
set_property PACKAGE_PIN H18 [get_ports {sw[5]}]
set_property PACKAGE_PIN H17 [get_ports {sw[6]}]
set_property PACKAGE_PIN M15 [get_ports {sw[7]}]
set_property IOSTANDARD LVCMOS18 [get_ports {sw[*]}]

# Reset button BTNC (bank 34)
set_property PACKAGE_PIN P16 [get_ports btnc]
set_property IOSTANDARD LVCMOS18 [get_ports btnc]
