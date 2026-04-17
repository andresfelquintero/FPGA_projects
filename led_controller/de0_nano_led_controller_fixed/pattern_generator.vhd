--===============================================================================
-- Pattern Generator Module
-- Generates various LED patterns for visual effects
-- Supports 8 different patterns with configurable speed
--===============================================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity pattern_generator is
    generic (
        -- Number of LEDs
        NUM_LEDS      : integer := 8;
        -- Clock frequency in Hz
        CLK_FREQ_HZ   : integer := 50000000
    );
    port (
        -- System clock and reset
        clk       : in  std_logic;
        rst_n     : in  std_logic;
        
        -- Pattern selection (0-7 for 8 patterns)
        pattern_sel : in  std_logic_vector(2 downto 0);
        
        -- Speed control (0=slow, 3=fast)
        speed       : in  std_logic_vector(1 downto 0);
        
        -- Direction control (0=forward, 1=reverse)
        direction   : in  std_logic;
        
        -- Pattern output (LED values before PWM)
        pattern_out : out std_logic_vector(NUM_LEDS-1 downto 0);
        
        -- Active LED position (for PWM intensity patterns)
        active_led  : out unsigned(2 downto 0)
    );
end entity pattern_generator;

architecture rtl of pattern_generator is
    -- Speed divider constants (base update rate)
    constant SPEED_DIV_0 : integer := 25000000;  -- 2 Hz (slow)
    constant SPEED_DIV_1 : integer := 12500000;  -- 4 Hz
    constant SPEED_DIV_2 : integer := 6250000;   -- 8 Hz
    constant SPEED_DIV_3 : integer := 3125000;   -- 16 Hz (fast)
    
    -- Speed counter
    signal speed_counter : unsigned(24 downto 0);
    signal speed_limit   : unsigned(24 downto 0);
    signal update_tick   : std_logic;
    
    -- Pattern position counter
    signal position      : unsigned(3 downto 0);
    
    -- Pattern signals
    signal all_on        : std_logic_vector(NUM_LEDS-1 downto 0);
    signal all_off       : std_logic_vector(NUM_LEDS-1 downto 0);
    signal chase_pattern : std_logic_vector(NUM_LEDS-1 downto 0);
    signal bounce_pattern: std_logic_vector(NUM_LEDS-1 downto 0);
    signal binary_count  : std_logic_vector(NUM_LEDS-1 downto 0);
    signal alternating   : std_logic_vector(NUM_LEDS-1 downto 0);
    signal fill_up       : std_logic_vector(NUM_LEDS-1 downto 0);
    signal fill_down     : std_logic_vector(NUM_LEDS-1 downto 0);
    
    -- Selected pattern output
    signal selected_pattern : std_logic_vector(NUM_LEDS-1 downto 0);
    
    -- Bounce direction (internal)
    signal bounce_dir    : std_logic;
    
begin
    -- Speed limit selection based on speed input
    speed_limit <= to_unsigned(SPEED_DIV_0, 25) when speed = "00" else
                   to_unsigned(SPEED_DIV_1, 25) when speed = "01" else
                   to_unsigned(SPEED_DIV_2, 25) when speed = "10" else
                   to_unsigned(SPEED_DIV_3, 25);
    
    -- Speed counter and update tick generator
    speed_counter_proc: process(clk, rst_n)
    begin
        if rst_n = '0' then
            speed_counter <= (others => '0');
            update_tick   <= '0';
        elsif rising_edge(clk) then
            update_tick <= '0';  -- Default
            
            if speed_counter >= speed_limit then
                speed_counter <= (others => '0');
                update_tick   <= '1';
            else
                speed_counter <= speed_counter + 1;
            end if;
        end if;
    end process speed_counter_proc;
    
    -- Position counter for pattern sequencing
    position_counter_proc: process(clk, rst_n)
    begin
        if rst_n = '0' then
            position <= (others => '0');
        elsif rising_edge(clk) then
            if update_tick = '1' then
                if direction = '0' then
                    -- Forward direction
                    if position >= NUM_LEDS-1 then
                        position <= (others => '0');
                    else
                        position <= position + 1;
                    end if;
                else
                    -- Reverse direction
                    if position = 0 then
                        position <= to_unsigned(NUM_LEDS-1, 4);
                    else
                        position <= position - 1;
                    end if;
                end if;
            end if;
        end if;
    end process position_counter_proc;
    
    -- Bounce direction handler (for bounce pattern)
    bounce_handler_proc: process(clk, rst_n)
    begin
        if rst_n = '0' then
            bounce_dir <= '0';
        elsif rising_edge(clk) then
            if update_tick = '1' then
                if position = 0 then
                    bounce_dir <= '0';  -- Go up
                elsif position = NUM_LEDS-1 then
                    bounce_dir <= '1';  -- Go down
                end if;
            end if;
        end if;
    end process bounce_handler_proc;
    
    -- Pattern: All LEDs ON
    all_on <= (others => '1');
    
    -- Pattern: All LEDs OFF
    all_off <= (others => '0');
    
    -- Pattern: Single LED chase
    process(position)
	 begin
		 chase_pattern <= (others => '0');
		 chase_pattern(to_integer(position)) <= '1';
	 end process;
    
    -- Pattern: Bouncing LED (ping-pong)
    process(position)
	 begin
		 bounce_pattern <= (others => '0');
		 bounce_pattern(to_integer(position)) <= '1';
	 end process;
    
    -- Pattern: Binary counter
    binary_count <= std_logic_vector(resize(position, NUM_LEDS));
    
    -- Pattern: Alternating LEDs
    alternating <= "10101010" when position(0) = '0' else "01010101";
    
    -- Pattern: Fill up (cumulative)
    fill_up_proc: process(position)
        variable temp : std_logic_vector(NUM_LEDS-1 downto 0);
    begin
        temp := (others => '0');
        for i in 0 to NUM_LEDS-1 loop
            if i <= to_integer(position) then
                temp(i) := '1';
            end if;
        end loop;
        fill_up <= temp;
    end process fill_up_proc;
    
    -- Pattern: Fill down (cumulative from top)
    fill_down_proc: process(position)
        variable temp : std_logic_vector(NUM_LEDS-1 downto 0);
    begin
        temp := (others => '0');
        for i in 0 to NUM_LEDS-1 loop
            if i >= (NUM_LEDS-1) - to_integer(position) then
                temp(i) := '1';
            end if;
        end loop;
        fill_down <= temp;
    end process fill_down_proc;
    
    -- Pattern multiplexer
    pattern_mux_proc: process(pattern_sel, all_on, all_off, chase_pattern, 
                              bounce_pattern, binary_count, alternating, 
                              fill_up, fill_down)
    begin
        case pattern_sel is
            when "000"  => selected_pattern <= all_off;        -- All off
            when "001"  => selected_pattern <= all_on;         -- All on
            when "010"  => selected_pattern <= chase_pattern;  -- Chase
            when "011"  => selected_pattern <= bounce_pattern; -- Bounce
            when "100"  => selected_pattern <= binary_count;   -- Binary count
            when "101"  => selected_pattern <= alternating;    -- Alternating
            when "110"  => selected_pattern <= fill_up;        -- Fill up
            when "111"  => selected_pattern <= fill_down;      -- Fill down
            when others => selected_pattern <= all_off;
        end case;
    end process pattern_mux_proc;
    
    -- Output assignments
    pattern_out <= selected_pattern;
    active_led  <= resize(position, 3);
    
end architecture rtl;
