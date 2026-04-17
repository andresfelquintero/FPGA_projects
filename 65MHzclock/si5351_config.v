module si5351_config (
    input  wire clk_50mhz,  // DE0-Nano 50MHz clock (Pin R8)
    input  wire rst_n,      // Active-low reset (push button)
    output wire i2c_scl,    // Connect to Si5351 SCL
    inout  wire i2c_sda,    // Connect to Si5351 SDA
    output reg  config_done, // Optional LED indicator to show completion
	 output wire led_scl,    // NEW: Monitor for SCL
    output wire led_sda     // NEW: Monitor for SDA
);

    // =======================================================================
    // 1. Initialization State Machine & ROM
    // =======================================================================
    wire i2c_busy;
    reg  i2c_start;
    reg  [7:0] reg_addr;
    reg  [7:0] reg_data;
    
    reg [4:0] rom_index;
    reg [2:0] state;
    
    localparam STATE_INIT = 0, STATE_WAIT = 1, STATE_LOAD = 2;
    localparam STATE_SEND = 3, STATE_DONE = 4;
	 
	 assign led_scl = i2c_scl;
    assign led_sda = i2c_sda;
    
    // 10ms power-up delay timer (50MHz * 0.01s = 500,000)
    reg [24:0] delay_timer;

    always @(posedge clk_50mhz or negedge rst_n) begin
        if (!rst_n) begin
            state       <= STATE_INIT;
            rom_index   <= 0;
            i2c_start   <= 0;
            delay_timer <= 0;
            config_done <= 0;
        end else begin
            case (state)
                STATE_INIT: begin
                    if (delay_timer < 25'd500_000) begin // Changed 19 to 25
                        delay_timer <= delay_timer + 1;
                    end else begin
                        delay_timer <=0;                // Added reset
                        state <= STATE_WAIT;
                    end
                end
                
                STATE_WAIT: begin
                    if (!i2c_busy) begin
                        // 0.5 second delay (50MHz * 0.5 = 25,000,000)
                        if (delay_timer < 25'd25_000_000) begin
                            delay_timer <= delay_timer + 1;
                        end else begin
                            delay_timer <= 0;
                            state <= STATE_LOAD;
                        end
                    end
                end
                
                STATE_LOAD: begin
                    // Register sequence for 25MHz -> 65MHz
                    case (rom_index)
                        0:  {reg_addr, reg_data} <= {8'd3,   8'hFF}; // Disable outputs
                        1:  {reg_addr, reg_data} <= {8'd16,  8'h4F}; // CLK0: MS0, PLLA, Integer, 8mA
                        2:  {reg_addr, reg_data} <= {8'd17,  8'h80}; // CLK1: Disable
                        3:  {reg_addr, reg_data} <= {8'd18,  8'h80}; // CLK2: Disable
                        // PLL A = 25MHz * 26 = 650MHz
                        4:  {reg_addr, reg_data} <= {8'd26,  8'h00};
                        5:  {reg_addr, reg_data} <= {8'd27,  8'h01};
                        6:  {reg_addr, reg_data} <= {8'd28,  8'h00};
                        7:  {reg_addr, reg_data} <= {8'd29,  8'h0B};
                        8:  {reg_addr, reg_data} <= {8'd30,  8'h00};
                        9:  {reg_addr, reg_data} <= {8'd31,  8'h00};
                        10: {reg_addr, reg_data} <= {8'd32,  8'h00};
                        11: {reg_addr, reg_data} <= {8'd33,  8'h00};
                        // MS0 = 650MHz / 10 = 65MHz
                        12: {reg_addr, reg_data} <= {8'd42,  8'h00};
                        13: {reg_addr, reg_data} <= {8'd43,  8'h01};
                        14: {reg_addr, reg_data} <= {8'd44,  8'h00};
                        15: {reg_addr, reg_data} <= {8'd45,  8'h03};
                        16: {reg_addr, reg_data} <= {8'd46,  8'h00};
                        17: {reg_addr, reg_data} <= {8'd47,  8'h00};
                        18: {reg_addr, reg_data} <= {8'd48,  8'h00};
                        19: {reg_addr, reg_data} <= {8'd49,  8'h00};
                        20: {reg_addr, reg_data} <= {8'd177, 8'hAC}; // Soft reset PLL A & B
                        21: {reg_addr, reg_data} <= {8'd3,   8'hFE}; // Enable CLK0
                        default: {reg_addr, reg_data} <= 16'h0000;
                    endcase
                    state <= STATE_SEND;
                end
                
                STATE_SEND: begin
                    i2c_start <= 1;
                    if (i2c_busy) begin
                        i2c_start <= 0;
                        if (rom_index < 21) begin
                            rom_index <= rom_index + 1;
                            state     <= STATE_WAIT;
                        end else begin
                            state <= STATE_DONE;
                        end
                    end
                end
                
                STATE_DONE: begin
                    config_done <= 1;
                end
            endcase
        end
    end

    // =======================================================================
    // 2. I2C Write-Only Master Core (100 kHz)
    // =======================================================================
    i2c_tx_core i2c_master (
        .clk(clk_50mhz),
        .rst_n(rst_n),
        .start(i2c_start),
        .device_addr(8'hC0), // 0x60 shifted left by 1 for write operation
        .reg_addr(reg_addr),
        .reg_data(reg_data),
        .scl(i2c_scl),
        .sda(i2c_sda),
        .busy(i2c_busy)
    );

endmodule


// =======================================================================
// Lightweight I2C Transmitter Module
// =======================================================================
module i2c_tx_core (
    input  wire clk,
    input  wire rst_n,
    input  wire start,
    input  wire [7:0] device_addr,
    input  wire [7:0] reg_addr,
    input  wire [7:0] reg_data,
    output reg  scl,
    inout  wire sda,
    output reg  busy
);

    reg [8:0] timer; // Clock divider for 100kHz (50MHz / 500 = 100kHz)
    reg [5:0] step;
    reg [26:0] shift_reg;
    reg sda_out;
    
    // Open-drain output simulation for I2C
    assign sda = (sda_out == 1'b0) ? 1'b0 : 1'bz;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scl     <= 1;
            sda_out <= 1;
            busy    <= 0;
            step    <= 0;
            timer   <= 0;
        end else begin
            if (start && !busy) begin
                busy      <= 1;
                step      <= 1;
                timer     <= 0;
                // Prepare shift register: DevAddr, 1'b1(ACK space), RegAddr, 1'b1(ACK), Data, 1'b1(ACK)
                shift_reg <= {device_addr, 1'b1, reg_addr, 1'b1, reg_data, 1'b1};
            end else if (busy) begin
                if (timer < 499) begin
                    timer <= timer + 1;
                end else begin
                    timer <= 0;
                    step  <= step + 1;
                end

                case (step)
                    // START Condition
                    1: sda_out <= 0; 
                    2: scl <= 0;     
                    
                    default: begin
                        // EXACTLY 27 steps of data transmission (Step 3 to 29)
                        if (step >= 3 && step <= 29) begin
                            if (timer == 0) begin // Middle of SCL low period
                                sda_out <= shift_reg[26];
                                shift_reg <= {shift_reg[25:0], 1'b0};
                            end
                            if (timer == 249) scl <= 1; // Rise SCL
                            if (timer == 499) scl <= 0; // Fall SCL
                            
                        end else if (step == 30) begin
                            // STOP condition setup (SDA low, then SCL high)
                            if (timer == 0) sda_out <= 0; 
                            if (timer == 249) scl <= 1;
                            
                        end else if (step == 31) begin
                            // STOP condition execute (SDA goes high while SCL is high)
                            if (timer == 249) begin 
                                sda_out <= 1; 
                                busy <= 0; 
                                step <= 0; 
                            end
                        end
                    end
                endcase
            end
        end
    end
endmodule