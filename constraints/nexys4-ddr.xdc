# Nexys4 DDR Rev. C, from the Digilent master XDC.
foreach {port pin} {
    CLK100MHZ E3 CPU_RESETN C12
    BTNC N17 BTNU M18 BTNL P17 BTNR M17 BTND P18
    SW1 L16 SW2 M13
    ACL_MISO E15 ACL_MOSI F14 ACL_SCLK F15 ACL_CSN D15
    AUD_PWM A11 AUD_SD D12
    VGA_HS B11 VGA_VS B12
    {VGA_R[0]} A3 {VGA_R[1]} B4 {VGA_R[2]} C5 {VGA_R[3]} A4
    {VGA_G[0]} C6 {VGA_G[1]} A5 {VGA_G[2]} B6 {VGA_G[3]} A6
    {VGA_B[0]} B7 {VGA_B[1]} C7 {VGA_B[2]} D7 {VGA_B[3]} D8
    {LED[0]} H17 {LED[1]} K15 {LED[2]} J13 {LED[3]} N14 {LED[4]} R18
} {
    set_property -dict [list PACKAGE_PIN $pin IOSTANDARD LVCMOS33] [get_ports $port]
}
create_clock -name board_clock -period 10.000 [get_ports CLK100MHZ]
# Only the asynchronous input paths are cut. The synchronizer stages are timed.
set_false_path -from [get_ports {BTNC BTNU BTNL BTNR BTND CPU_RESETN SW1 SW2 ACL_MISO}]
