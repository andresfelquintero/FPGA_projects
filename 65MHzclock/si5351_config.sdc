# Define the 50 MHz base clock on pin clk_50mhz
create_clock -name clk_50mhz -period 20.000 [get_ports {clk_50mhz}]
derive_clock_uncertainty