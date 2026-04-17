#===============================================================================
# Timing Constraints for LED Controller - Fixed
#===============================================================================

# Create Clock
create_clock -name clk_50mhz -period 20.000 [get_ports clk_50mhz]

# Automatic uncertainty calculation
derive_clock_uncertainty

# Input delays (relaxed for buttons/switches - they're asynchronous)
set_input_delay -clock clk_50mhz -max 10.000 [get_ports {key[*] sw[*]}]
set_input_delay -clock clk_50mhz -min 0.000 [get_ports {key[*] sw[*]}]

# Output delays (LEDs don't need tight timing)
set_false_path -to [get_ports {led[*]}]

