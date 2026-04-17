--===============================================================================
-- Button Controller Module
-- Debounces buttons and generates single-pulse outputs
-- Supports both short press and long press detection
--===============================================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity button_controller is
    generic (
        -- Clock frequency in Hz
        CLK_FREQ_HZ      : integer := 50000000;
        -- Debounce time in milliseconds
        DEBOUNCE_MS      : integer := 20;
        -- Long press time in milliseconds
        LONG_PRESS_MS    : integer := 500;
        -- Auto-repeat initial delay in milliseconds
        REPEAT_DELAY_MS  : integer := 400;
        -- Auto-repeat rate in milliseconds
        REPEAT_RATE_MS   : integer := 100
    );
    port (
        -- System clock and reset
        clk   : in  std_logic;
        rst_n : in  std_logic;
        
        -- Raw button inputs (active low on DE0-nano)
        btn_raw : in  std_logic_vector(1 downto 0);
        
        -- Debounced button outputs (active high)
        btn_debounced : out std_logic_vector(1 downto 0);
        
        -- Single pulse outputs (one clock cycle per press)
        btn_pressed   : out std_logic_vector(1 downto 0);
        
        -- Long press outputs
        btn_long_press : out std_logic_vector(1 downto 0);
        
        -- Auto-repeat outputs
        btn_repeat    : out std_logic_vector(1 downto 0)
    );
end entity button_controller;

architecture rtl of button_controller is
    -- Debounce counter limit
    constant DEBOUNCE_LIMIT : integer := (CLK_FREQ_HZ / 1000) * DEBOUNCE_MS;
    constant LONG_PRESS_LIMIT : integer := (CLK_FREQ_HZ / 1000) * LONG_PRESS_MS;
    constant REPEAT_DELAY_LIMIT : integer := (CLK_FREQ_HZ / 1000) * REPEAT_DELAY_MS;
    constant REPEAT_RATE_LIMIT : integer := (CLK_FREQ_HZ / 1000) * REPEAT_RATE_MS;
    
    -- Synchronized button signals
    signal btn_sync1 : std_logic_vector(1 downto 0);
    signal btn_sync2 : std_logic_vector(1 downto 0);
    
    -- Debounced button state
    signal btn_state : std_logic_vector(1 downto 0);
    
    -- Debounce counters
    signal debounce_counter : unsigned(23 downto 0);
    signal debounce_done    : std_logic_vector(1 downto 0);
    
    -- Press duration counters
    signal press_counter    : unsigned(25 downto 0);
    signal long_press_detected : std_logic_vector(1 downto 0);
    
    -- Repeat counter
    signal repeat_counter   : unsigned(23 downto 0);
    signal repeat_active    : std_logic_vector(1 downto 0);
    
    -- Previous state for edge detection
    signal btn_prev         : std_logic_vector(1 downto 0);
    
    -- Button press detected
    signal press_detected   : std_logic_vector(1 downto 0);
    
begin
    -- Button synchronization (2-stage synchronizer)
    -- Prevents metastability from asynchronous button inputs
    sync_proc: process(clk, rst_n)
    begin
        if rst_n = '0' then
            btn_sync1 <= (others => '1');  -- Buttons are active low
            btn_sync2 <= (others => '1');
        elsif rising_edge(clk) then
            btn_sync1 <= btn_raw;
            btn_sync2 <= btn_sync1;
        end if;
    end process sync_proc;
    
    -- Debounce process for each button
    debounce_proc: process(clk, rst_n)
    begin
        if rst_n = '0' then
            debounce_counter <= (others => '0');
            btn_state        <= (others => '1');  -- Inactive state
            debounce_done    <= (others => '0');
        elsif rising_edge(clk) then
            debounce_done <= (others => '0');
            
            for i in 0 to 1 loop
                -- Check if button state is stable
                if btn_sync2(i) = btn_state(i) then
                    debounce_counter <= (others => '0');
                else
                    -- Count while button is different from stable state
                    if debounce_counter >= DEBOUNCE_LIMIT then
                        debounce_counter <= (others => '0');
                        btn_state(i)     <= btn_sync2(i);
                        debounce_done(i) <= '1';
                    else
                        debounce_counter <= debounce_counter + 1;
                    end if;
                end if;
            end loop;
        end if;
    end process debounce_proc;
    
    -- Press duration and long press detection
    press_duration_proc: process(clk, rst_n)
    begin
        if rst_n = '0' then
            press_counter       <= (others => '0');
            long_press_detected <= (others => '0');
            repeat_counter      <= (others => '0');
            repeat_active       <= (others => '0');
        elsif rising_edge(clk) then
            for i in 0 to 1 loop
                -- Button is pressed (active low, so inverted)
                if btn_state(i) = '0' then
                    -- Count press duration
                    press_counter <= press_counter + 1;
                    
                    -- Detect long press
                    if press_counter >= LONG_PRESS_LIMIT and long_press_detected(i) = '0' then
                        long_press_detected(i) <= '1';
                        repeat_active(i)       <= '1';
                        repeat_counter         <= (others => '0');
                    end if;
                    
                    -- Handle auto-repeat
                    if repeat_active(i) = '1' then
                        if repeat_counter >= REPEAT_RATE_LIMIT then
                            repeat_counter <= (others => '0');
                        else
                            repeat_counter <= repeat_counter + 1;
                        end if;
                    elsif press_counter >= REPEAT_DELAY_LIMIT then
                        repeat_active(i) <= '1';
                        repeat_counter   <= (others => '0');
                    end if;
                else
                    -- Button released
                    press_counter       <= (others => '0');
                    long_press_detected(i) <= '0';
                    repeat_active(i)    <= '0';
                    repeat_counter      <= (others => '0');
                end if;
            end loop;
        end if;
    end process press_duration_proc;
    
    -- Edge detection for single pulse generation
    edge_detect_proc: process(clk, rst_n)
    begin
        if rst_n = '0' then
            btn_prev <= (others => '1');
        elsif rising_edge(clk) then
            btn_prev <= btn_state;
        end if;
    end process edge_detect_proc;
    
    -- Generate single pulse on falling edge (button press)
    press_detected(0) <= '1' when (btn_prev(0) = '1' and btn_state(0) = '0') else '0';
    press_detected(1) <= '1' when (btn_prev(1) = '1' and btn_state(1) = '0') else '0';
    
    -- Output assignments
    -- Debounced outputs (inverted so active high = pressed)
    btn_debounced(0) <= not btn_state(0);
    btn_debounced(1) <= not btn_state(1);
    
    -- Single pulse outputs
    btn_pressed(0) <= press_detected(0);
    btn_pressed(1) <= press_detected(1);
    
    -- Long press outputs
    btn_long_press(0) <= long_press_detected(0);
    btn_long_press(1) <= long_press_detected(1);
    
    -- Auto-repeat outputs (pulse at repeat rate)
    btn_repeat(0) <= repeat_active(0) when repeat_counter >= REPEAT_RATE_LIMIT else '0';
    btn_repeat(1) <= repeat_active(1) when repeat_counter >= REPEAT_RATE_LIMIT else '0';
    
end architecture rtl;
