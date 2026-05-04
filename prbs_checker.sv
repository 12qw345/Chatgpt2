//==============================================================================
// Module: prbs_checker
// Description: PRBS-32 checker with dual clock domain inputs
//              Verifies received PRBS sequence against expected pattern
//==============================================================================

module prbs_checker #(
    parameter int WIDTH     = 32,
    parameter int OUT_WIDTH = 16
) (
    // Clock and Reset
    input  logic                  clk_32,
    input  logic                  clk_16,
    input  logic                  rst_n,
    
    // Control
    input  logic                  enable,
    input  logic                  loadseed,  // Level signal from testbench
    
    // Input Data (clk_16 domain)
    input  logic [OUT_WIDTH-1:0]  prbs_in,
    
    // Output
    output logic [OUT_WIDTH-1:0]  error_cnt,
    output logic                  error
);

    //==========================================================================
    // Local Parameters
    //==========================================================================
    localparam int LFSR_WIDTH = WIDTH;
    localparam int TAP1       = 31;  // PRBS-32 polynomial tap positions
    localparam int TAP2       = 28;
    
    //==========================================================================
    // Internal Signals - clk_16 domain
    //==========================================================================
    logic [OUT_WIDTH-1:0]         prbs_delayed;
    logic [WIDTH-1:0]             seed_comb;
    
    //==========================================================================
    // Internal Signals - clk_32 domain
    //==========================================================================
    logic [WIDTH-1:0]             lfsr_reg;
    logic [WIDTH-1:0]             lfsr_temp;
    logic [WIDTH-1:0]             prbs_next_rx;
    logic [WIDTH-1:0]             seed_reg;
    logic                         aligned;
    
    // Synchronized signals
    logic [WIDTH-1:0]             seed_comb_sync_ff1;
    logic [WIDTH-1:0]             seed_comb_sync_ff2;
    logic [WIDTH-1:0]             seed_comb_sync;
    
    logic                         loadseed_sync_ff1;
    logic                         loadseed_sync_ff2;
    logic                         loadseed_sync_ff3;
    logic                         loadseed_pulse;
    
    logic                         enable_sync_ff1;
    logic                         enable_sync_ff2;
    logic                         enable_clk32;
    
    //==========================================================================
    // Enable Synchronizer (clk_32 domain)
    //==========================================================================
    always_ff @(posedge clk_32 or negedge rst_n) begin
        if (!rst_n) begin
            enable_sync_ff1 <= 1'b0;
            enable_sync_ff2 <= 1'b0;
        end else begin
            enable_sync_ff1 <= enable;
            enable_sync_ff2 <= enable_sync_ff1;
        end
    end
    
    assign enable_clk32 = enable_sync_ff2;
    
    //==========================================================================
    // PRBS Generation Logic (Combinational)
    // Same polynomial as generator
    //==========================================================================
    always_comb begin
        lfsr_temp    = lfsr_reg;
        prbs_next_rx = {LFSR_WIDTH{1'b0}};
        
        for (int i = 0; i < WIDTH; i++) begin
            lfsr_temp = {lfsr_temp[WIDTH-2:0], lfsr_temp[TAP1] ^ lfsr_temp[TAP2]};
            prbs_next_rx[WIDTH-1-i] = lfsr_temp[0];
        end
    end
    
    //==========================================================================
    // Input Data Delay (clk_16 domain)
    // Delay incoming data by one cycle
    //==========================================================================
    always_ff @(posedge clk_16 or negedge rst_n) begin
        if (!rst_n) begin
            prbs_delayed <= {OUT_WIDTH{1'b0}};
        end else begin
            prbs_delayed <= prbs_in;
        end
    end
    
    //==========================================================================
    // Seed Combination (clk_16 domain)
    // Combine two consecutive 16-bit words into 32-bit seed
    //==========================================================================
    always_ff @(posedge clk_16 or negedge rst_n) begin
        if (!rst_n) begin
            seed_comb <= {WIDTH{1'b0}};
        end else begin
            seed_comb <= {prbs_delayed, prbs_in};
        end
    end
    
    //==========================================================================
    // Seed Synchronizer (clk_16 -> clk_32)
    // Multi-bit CDC requires careful handling
    //==========================================================================
    always_ff @(posedge clk_32 or negedge rst_n) begin
        if (!rst_n) begin
            seed_comb_sync_ff1 <= {WIDTH{1'b0}};
            seed_comb_sync_ff2 <= {WIDTH{1'b0}};
        end else begin
            seed_comb_sync_ff1 <= seed_comb;
            seed_comb_sync_ff2 <= seed_comb_sync_ff1;
        end
    end
    
    assign seed_comb_sync = seed_comb_sync_ff2;
    
    //==========================================================================
    // Loadseed Synchronizer and Edge Detector (clk_32 domain)
    // 3-FF synchronizer for edge detection
    //==========================================================================
    always_ff @(posedge clk_32 or negedge rst_n) begin
        if (!rst_n) begin
            loadseed_sync_ff1 <= 1'b0;
            loadseed_sync_ff2 <= 1'b0;
            loadseed_sync_ff3 <= 1'b0;
        end else begin
            loadseed_sync_ff1 <= loadseed;
            loadseed_sync_ff2 <= loadseed_sync_ff1;
            loadseed_sync_ff3 <= loadseed_sync_ff2;
        end
    end
    
    // Rising edge detector
    assign loadseed_pulse = loadseed_sync_ff2 & ~loadseed_sync_ff3;
    
    //==========================================================================
    // Seed Register (clk_32 domain)
    //==========================================================================
    always_ff @(posedge clk_32 or negedge rst_n) begin
        if (!rst_n) begin
            seed_reg <= {WIDTH{1'b0}};
        end else if (loadseed_pulse) begin
            seed_reg <= seed_comb_sync;
        end
    end
    
    //==========================================================================
    // LFSR Register (clk_32 domain)
    //==========================================================================
    always_ff @(posedge clk_32 or negedge rst_n) begin
        if (!rst_n) begin
            lfsr_reg <= {WIDTH{1'b0}};
            aligned  <= 1'b0;
        end else if (loadseed_pulse) begin
            lfsr_reg <= seed_comb_sync;
            aligned  <= 1'b1;
        end else if (enable_clk32 && aligned) begin
            lfsr_reg <= lfsr_temp;
        end
    end
    
    //==========================================================================
    // Error Detection (clk_32 domain)
    //==========================================================================
    always_ff @(posedge clk_32 or negedge rst_n) begin
        if (!rst_n) begin
            error     <= 1'b0;
            error_cnt <= {OUT_WIDTH{1'b0}};
        end else if (enable_clk32 && aligned) begin
            if (seed_comb_sync != prbs_next_rx) begin
                error     <= 1'b1;
                error_cnt <= error_cnt + 1'b1;
            end else begin
                error <= 1'b0;
            end
        end
    end
    
    //==========================================================================
    // Assertions
    //==========================================================================
    // synthesis translate_off
    initial begin
        assert (WIDTH == 32) 
            else $error("WIDTH must be 32 for PRBS-32 polynomial");
        assert (OUT_WIDTH == 16) 
            else $error("OUT_WIDTH must be 16 for current implementation");
        assert (WIDTH == 2 * OUT_WIDTH)
            else $error("WIDTH must be exactly 2x OUT_WIDTH");
    end
    // synthesis translate_on

endmodule
