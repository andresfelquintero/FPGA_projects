--===============================================================================
-- LED Controller Top Level Entity
-- Multi-Mode LED Pattern Controller with PWM Dimming for DE0-nano
-- 
-- Features:
--   - 8 different LED patterns
--   - 256-level PWM dimming
--   - Button-controlled pattern selection and brightness
--   - Adjustable speed and direction
--
-- Button Mapping:
--   KEY0: Short press = Next pattern, Long press = Toggle direction
--   KEY1: Short press = Increase brightness, Long press = Decrease brightness
--         (with auto-repeat for continuous adjustment)
--
-- DIP Switch Mapping (optional):
--   SW0-SW2: Direct pattern selection (overrides button)
--   SW3:     Speed selection bit 0
--===============================================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity led_controller_top is
    generic (
        -- System clock frequency (DE0-nano has 50MHz oscillator)
        CLK_FREQ_HZ : integer := 50000000;
        -- Number of LEDs on DE0-nano
        NUM_LEDS    : integer := 8
    );
    port (
        -- Clock and reset
        -- 50MHz clock from oscillator
        clk_50mhz : in  std_logic;
        -- Active low reset (not connected on DE0-nano, tie to '1')
      --  rst_n     : in  std_logic;
        
        -- Button inputs (active low)
        key : in  std_logic_vector(1 downto 0);
        
        -- DIP switch inputs (active high)
        sw  : in  std_logic_vector(3 downto 0);
        
        -- LED outputs (active high, drive LEDs)
        led : out std_logic_vector(NUM_LEDS-1 downto 0)
    );
end entity led_controller_top;

architecture structural of led_controller_top is
    
    --=========================================================================
    -- Component Declarations
    --=========================================================================
    
    component pwm_dimmer is
        generic (
            PWM_RESOLUTION : integer := 8;
            CLK_FREQ_HZ    : integer := 50000000;
            PWM_FREQ_HZ    : integer := 1000
        );
        port (
            clk        : in  std_logic;
            rst_n      : in  std_logic;
            brightness : in  std_logic_vector(7 downto 0);
            pwm_out    : out std_logic
        );
    end component pwm_dimmer;
    
    component pattern_generator is
        generic (
            NUM_LEDS    : integer := 8;
            CLK_FREQ_HZ : integer := 50000000
        );
        port (
            clk         : in  std_logic;
            rst_n       : in  std_logic;
            pattern_sel : in  std_logic_vector(2 downto 0);
            speed       : in  std_logic_vector(1 downto 0);
            direction   : in  std_logic;
            pattern_out : out std_logic_vector(NUM_LEDS-1 downto 0);
            active_led  : out unsigned(2 downto 0)
        );
    end component pattern_generator;
    
    component button_controller is
        generic (
            CLK_FREQ_HZ     : integer := 50000000;
            DEBOUNCE_MS     : integer := 20;
            LONG_PRESS_MS   : integer := 500;
            REPEAT_DELAY_MS : integer := 400;
            REPEAT_RATE_MS  : integer := 100
        );
        port (
            clk            : in  std_logic;
            rst_n          : in  std_logic;
            btn_raw        : in  std_logic_vector(1 downto 0);
            btn_debounced  : out std_logic_vector(1 downto 0);
            btn_pressed    : out std_logic_vector(1 downto 0);
            btn_long_press : out std_logic_vector(1 downto 0);
            btn_repeat     : out std_logic_vector(1 downto 0)
        );
    end component button_controller;
    
    --=========================================================================
    -- Internal Signals
    --=========================================================================
    
    -- Button controller outputs
    -- signal btn_debounced  : std_logic_vector(1 downto 0);
    signal btn_pressed    : std_logic_vector(1 downto 0);
    signal btn_long_press : std_logic_vector(1 downto 0);
    signal btn_repeat     : std_logic_vector(1 downto 0);
    
    -- Pattern control signals
    signal pattern_sel    : std_logic_vector(2 downto 0);
    signal pattern_sel_reg: unsigned(2 downto 0);
    signal speed          : std_logic_vector(1 downto 0);
    signal direction      : std_logic;
    signal pattern_out    : std_logic_vector(NUM_LEDS-1 downto 0);
    signal active_led     : unsigned(2 downto 0);
    
    -- Brightness control
    signal brightness     : unsigned(7 downto 0);
    signal brightness_reg : std_logic_vector(7 downto 0);
    
    -- PWM outputs for each LED
    signal pwm_outputs    : std_logic_vector(NUM_LEDS-1 downto 0);
    
    -- LED intensity modulation (for breathing effects)
    signal intensity_mod  : unsigned(7 downto 0);
    signal use_intensity  : std_logic;
    
    -- Final brightness per LED
    type brightness_array_t is array (0 to NUM_LEDS-1) of std_logic_vector(7 downto 0);
	 signal led_brightness : brightness_array_t;
    signal rst_n : std_logic;
    --=========================================================================
    -- Constants
    --=========================================================================
    
    -- Brightness step for adjustment
    constant BRIGHTNESS_STEP : unsigned(7 downto 0) := to_unsigned(16, 8);
    
    -- Minimum and maximum brightness
    constant MIN_BRIGHTNESS : unsigned(7 downto 0) := to_unsigned(0, 8);
    constant MAX_BRIGHTNESS : unsigned(7 downto 0) := to_unsigned(255, 8);
    
begin
        rst_n <= '1';  -- ADD THIS LINE (tie reset high since no hardware reset on DE0-nano)
    --=========================================================================
    -- Button Controller Instance
    --=========================================================================
    btn_ctrl: button_controller
        generic map (
            CLK_FREQ_HZ     => CLK_FREQ_HZ,
            DEBOUNCE_MS     => 20,
            LONG_PRESS_MS   => 600,
            REPEAT_DELAY_MS => 400,
            REPEAT_RATE_MS  => 80
        )
        port map (
            clk            => clk_50mhz,
            rst_n          => rst_n,
            btn_raw        => key,
     --       btn_debounced  => btn_debounced,
            btn_pressed    => btn_pressed,
            btn_long_press => btn_long_press,
            btn_repeat     => btn_repeat
        );
    
    --=========================================================================
    -- Pattern Selection Control
    --=========================================================================
    -- Use DIP switches if SW0-SW2 are not all zero, otherwise use button control
    pattern_sel <= sw(2 downto 0) when sw(2 downto 0) /= "000" else
                   std_logic_vector(pattern_sel_reg);
    
    -- Speed from DIP switch or default
    speed <= sw(3 downto 2);
    
    -- Pattern selection process (KEY0)
    pattern_sel_proc: process(clk_50mhz, rst_n)
    begin
        if rst_n = '0' then
            pattern_sel_reg <= (others => '0');
            direction       <= '0';
        elsif rising_edge(clk_50mhz) then
            -- Short press: next pattern
            if btn_pressed(0) = '1' and btn_long_press(0) = '0' then
                if pattern_sel_reg >= 7 then
                    pattern_sel_reg <= (others => '0');
                else
                    pattern_sel_reg <= pattern_sel_reg + 1;
                end if;
            end if;
            
            -- Long press: toggle direction
            if btn_long_press(0) = '1' and btn_pressed(0) = '1' then
                direction <= not direction;
            end if;
        end if;
    end process pattern_sel_proc;
    
    --=========================================================================
    -- Brightness Control (KEY1)
    --=========================================================================
    brightness_ctrl_proc: process(clk_50mhz, rst_n)
    begin
        if rst_n = '0' then
            brightness <= to_unsigned(128, 8);  -- Start at 50% brightness
        elsif rising_edge(clk_50mhz) then
            -- Short press or repeat: increase brightness
            if (btn_pressed(1) = '1' or btn_repeat(1) = '1') and 
               btn_long_press(1) = '0' then
                if brightness <= MAX_BRIGHTNESS - BRIGHTNESS_STEP then
                    brightness <= brightness + BRIGHTNESS_STEP;
                else
                    brightness <= MAX_BRIGHTNESS;
                end if;
            end if;
            
            -- Long press with repeat: decrease brightness
            if btn_long_press(1) = '1' and (btn_pressed(1) = '1' or btn_repeat(1) = '1') then
                if brightness >= MIN_BRIGHTNESS + BRIGHTNESS_STEP then
                    brightness <= brightness - BRIGHTNESS_STEP;
                else
                    brightness <= MIN_BRIGHTNESS;
                end if;
            end if;
        end if;
    end process brightness_ctrl_proc;
    
    -- Register brightness for glitch-free operation
    brightness_reg <= std_logic_vector(brightness);
    
    --=========================================================================
    -- Pattern Generator Instance
    --=========================================================================
    pattern_gen: pattern_generator
        generic map (
            NUM_LEDS    => NUM_LEDS,
            CLK_FREQ_HZ => CLK_FREQ_HZ
        )
        port map (
            clk         => clk_50mhz,
            rst_n       => rst_n,
            pattern_sel => pattern_sel,
            speed       => speed,
            direction   => direction,
            pattern_out => pattern_out,
            active_led  => active_led
        );
    
    --=========================================================================
    -- PWM Dimmer Instances (one per LED)
    --=========================================================================
    -- Each LED gets its own PWM dimmer with the same brightness setting
    -- The pattern determines which LEDs are active
    
    pwm_gen: for i in 0 to NUM_LEDS-1 generate
    -- When pattern bit is set, use the brightness value
    -- When pattern bit is clear, LED is off (brightness = 0)
    led_brightness(i) <= brightness_reg when pattern_out(i) = '1' else (others => '0');
    
    pwm_inst: pwm_dimmer
        generic map (
            PWM_RESOLUTION => 8,
            CLK_FREQ_HZ    => CLK_FREQ_HZ,
            PWM_FREQ_HZ    => 1000
        )
        port map (
            clk        => clk_50mhz,
            rst_n      => rst_n,
            brightness => led_brightness(i),  -- Changed to index into array
            pwm_out    => pwm_outputs(i)
        );
	 end generate pwm_gen;
    
    --=========================================================================
    -- LED Output Assignment
    --=========================================================================
    -- Connect PWM outputs to LEDs
    led <= pwm_outputs;
    
end architecture structural;
