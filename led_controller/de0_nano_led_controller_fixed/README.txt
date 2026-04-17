================================================================================
MULTI-MODE LED PATTERN CONTROLLER WITH PWM DIMMING
For DE0-nano FPGA Development Board (Cyclone IV E)
================================================================================

PROJECT FILES (all in this folder):
-----------------------------------
  led_controller.qpf       - Quartus Project File (OPEN THIS FILE)
  led_controller.qsf       - Quartus Settings & Pin Assignments
  led_controller.sdc       - Timing Constraints
  led_controller_top.vhd   - Top-level VHDL entity
  pwm_dimmer.vhd           - PWM dimming module
  pattern_generator.vhd    - LED pattern generator
  button_controller.vhd    - Button debouncer


HOW TO OPEN IN QUARTUS PRIME:
-----------------------------
1. Open Quartus Prime software
2. Click: File -> Open Project...
3. Navigate to this folder
4. Select: led_controller.qpf
5. Click: Open

DO NOT open the .qsf or .vhd files directly - always open the .qpf file!


HOW TO COMPILE:
---------------
1. After opening the project, click: Processing -> Start Compilation
   (or press Ctrl+L)
2. Wait for compilation to complete (should show "Full Compilation was successful")


HOW TO PROGRAM THE FPGA:
------------------------
1. Connect DE0-nano board via USB cable
2. Click: Tools -> Programmer
3. Click: Hardware Setup... -> Select USB-Blaster -> Close
4. Click: Auto Detect (should detect EP4CE22 device)
5. Click: Add File... -> Select output_files/led_controller.sof
6. Check the "Program/Configure" checkbox
7. Click: Start


FEATURES:
---------
- 8 LED Patterns: All Off, All On, Chase, Bounce, Binary Count, 
  Alternating, Fill Up, Fill Down
- 256-level PWM dimming (smooth brightness control)
- Button control with debouncing
- Adjustable speed (via DIP switches)
- Direction control


BUTTON CONTROLS:
----------------
  KEY0 (Short Press): Next pattern
  KEY0 (Long Press):  Toggle direction
  KEY1 (Short Press): Increase brightness
  KEY1 (Long Press):  Decrease brightness


DIP SWITCH CONTROLS:
--------------------
  SW[2:0]: Pattern selection (000 = use buttons, 001-111 = direct pattern)
  SW[3:2]: Speed selection (00=slow, 01=medium, 10=fast, 11=very fast)


TROUBLESHOOTING:
----------------
- If Quartus says "can't find file", make sure ALL .vhd files are in the 
  same folder as the .qpf file
- If compilation fails, check that you're using Quartus Prime version 
  20.1 or later (preferably 22.1)
- If programming fails, check USB-Blaster driver is installed


BOARD CONNECTIONS:
------------------
- PIN_R8  = 50MHz Clock
- PIN_J15 = KEY0 (Button)
- PIN_E1  = KEY1 (Button)
- PIN_M1  = SW0 (DIP Switch)
- PIN_T8  = SW1 (DIP Switch)
- PIN_B9  = SW2 (DIP Switch)
- PIN_M15 = SW3 (DIP Switch)
- PIN_A15-A11, D1, F3, B1, L3 = LED0-LED7

================================================================================
