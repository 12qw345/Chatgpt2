//==============================================================================
// Module: prbs_generator
// Description: PRBS-32 generator with dual clock domain outputs
//              Generates 32-bit PRBS and outputs 16-bit words at lower clock rate
//==============================================================================

module prbs_generator #(
    parameter int WIDTH     = 32,
    parameter int OUT_WIDTH = 16
) (
    // Clock and Reset
    input  logic                  clk_32,
    input  logic                  clk_16,
    input  logic                  rst_n,
    
    // Control
    input  logic                  enable,
    
    // Configuration
    input  logic [WIDTH-1:0]      seed,
    
    // Output
    output logic [OUT_WIDTH-1:0]  prbs16_out,
    output logic                  valid_out
);

    //==========================================================================
    // Local Parameters
    //==========================================================================
    localparam int LFSR_WIDTH     = WIDTH;
    localparam int TAP1           = 31;  // PRBS-32 polynomial tap positions
    localparam int TAP2           = 28;
    localparam int HALF_SEL_WIDTH = 1;
    
    //==========================================================================
    // Internal Signals - clk_32 domain
    //==========================================================================
    logic [LFSR_WIDTH-1:0]        lfsr_reg;
    logic [LFSR_WIDTH-1:0]        lfsr_next;
    logic [LFSR_WIDTH-1:0]        lfsr_temp;
    
    // Enable synchronizer for clk_32 domain
    logic                         enable_sync_ff1;
    logic                         enable_sync_ff2;
    logic                         enable_clk32;
    
    //==========================================================================
    // Internal Signals - clk_16 domain
    //==========================================================================
    logic [LFSR_WIDTH-1:0]        prbs32_reg;
    logic                         half_sel;
    
    // Enable synchronizer for clk_16 domain
    logic                         enable_sync_16_ff1;
    logic                         enable_sync_16_ff2;
    logic                         enable_clk16;
    
    //==========================================================================
    // Enable Synchronizer for clk_32 domain (2-FF synchronizer)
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
    // Enable Synchronizer for clk_16 domain (2-FF synchronizer)
    //==========================================================================
    always_ff @(posedge clk_16 or negedge rst_n) begin
        if (!rst_n) begin
            enable_sync_16_ff1 <= 1'b0;
            enable_sync_16_ff2 <= 1'b0;
        end else begin
            enable_sync_16_ff1 <= enable;
            enable_sync_16_ff2 <= enable_sync_16_ff1;
        end
    end
    
    assign enable_clk16 = enable_sync_16_ff2;
    
    //==========================================================================
    // PRBS Generation Logic (Combinational)
    // Advances LFSR by WIDTH steps per clock cycle
    //==========================================================================
    always_comb begin
        lfsr_temp = lfsr_reg;
        lfsr_next = {LFSR_WIDTH{1'b0}};
        
        for (int i = 0; i < WIDTH; i++) begin
            lfsr_temp = {lfsr_temp[WIDTH-2:0], lfsr_temp[TAP1] ^ lfsr_temp[TAP2]};
            lfsr_next[WIDTH-1-i] = lfsr_temp[0];
        end
    end
    
    //==========================================================================
    // LFSR Register (clk_32 domain)
    //==========================================================================
    always_ff @(posedge clk_32 or negedge rst_n) begin
        if (!rst_n) begin
            lfsr_reg <= seed;
        end else if (enable_clk32) begin
            lfsr_reg <= lfsr_temp;
        end
    end
    
    //==========================================================================
    // Output Generation (clk_16 domain)
    // Splits 32-bit PRBS into two 16-bit words
    // NOTE: This crosses clock domains - prbs_next is generated in clk_32
    //       and sampled in clk_16. The design assumes clk_16 is exactly
    //       half the frequency of clk_32, providing stable sampling.
    //==========================================================================
    always_ff @(posedge clk_16 or negedge rst_n) begin
        if (!rst_n) begin
            prbs32_reg <= {LFSR_WIDTH{1'b0}};
            half_sel   <= 1'b0;
            prbs16_out <= {OUT_WIDTH{1'b0}};
            valid_out  <= 1'b0;
        end else if (enable_clk16) begin
            // Capture the current PRBS value
            prbs32_reg <= lfsr_next;
            half_sel   <= ~half_sel;
            
            // Output lower or upper half based on half_sel
            if (half_sel == 1'b0) begin
                prbs16_out <= prbs32_reg[OUT_WIDTH-1:0];
                valid_out  <= 1'b1;
            end else begin
                prbs16_out <= prbs32_reg[WIDTH-1:OUT_WIDTH];
                valid_out  <= 1'b1;
            end
        end else begin
            valid_out <= 1'b0;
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
