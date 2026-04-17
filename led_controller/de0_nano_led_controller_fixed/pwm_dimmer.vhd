--===============================================================================
-- PWM Dimmer Module
-- Generates PWM signal for LED brightness control
-- Supports 256 brightness levels (8-bit resolution)
--===============================================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity pwm_dimmer is
    generic (
        -- PWM resolution (8-bit = 256 levels)
        PWM_RESOLUTION : integer := 8;
        -- Clock frequency in Hz
        CLK_FREQ_HZ    : integer := 50000000;
        -- PWM frequency in Hz (default 1kHz for smooth dimming)
        PWM_FREQ_HZ    : integer := 1000
    );
    port (
        -- System clock and reset
        clk     : in  std_logic;
        rst_n   : in  std_logic;
        
        -- Brightness input (0-255, 0=off, 255=full brightness)
        brightness : in  std_logic_vector(PWM_RESOLUTION-1 downto 0);
        
        -- PWM output
        pwm_out : out std_logic
    );
end entity pwm_dimmer;

architecture rtl of pwm_dimmer is
    -- Calculate counter max value based on PWM frequency
    constant COUNTER_MAX : integer := 255;  -- Full 8-bit range
    
    -- Counter for PWM period
    signal pwm_counter : unsigned(PWM_RESOLUTION-1 downto 0);
    
    -- Registered brightness value for glitch-free operation
    signal brightness_reg : unsigned(PWM_RESOLUTION-1 downto 0);
    
    -- PWM output signal
    signal pwm_signal : std_logic;
    
begin
    -- PWM counter process
    -- Counts from 0 to 255 at PWM frequency
    pwm_counter_proc: process(clk, rst_n)
    begin
        if rst_n = '0' then
            pwm_counter <= (others => '0');
        elsif rising_edge(clk) then
            if pwm_counter >= COUNTER_MAX then
                pwm_counter <= (others => '0');
            else
                pwm_counter <= pwm_counter + 1;
            end if;
        end if;
    end process pwm_counter_proc;
    
    -- Brightness register process
    -- Latches brightness value at the end of each PWM period
    brightness_reg_proc: process(clk, rst_n)
    begin
        if rst_n = '0' then
            brightness_reg <= (others => '0');
        elsif rising_edge(clk) then
            if pwm_counter >= COUNTER_MAX then
                brightness_reg <= unsigned(brightness);
            end if;
        end if;
    end process brightness_reg_proc;
    
    -- PWM generation logic
    -- Output is HIGH when counter < brightness value
    pwm_signal <= '1' when pwm_counter < brightness_reg else '0';
    
    -- Output assignment
    pwm_out <= pwm_signal;
    
end architecture rtl;
