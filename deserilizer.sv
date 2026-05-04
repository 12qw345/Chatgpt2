//==============================================================================
// Module: deserializer
// Description: Serial-to-parallel converter with clock domain crossing
//              Converts serial input to 16-bit parallel data
//==============================================================================

module deserializer #(
    parameter int OUT_WIDTH = 16
) (
    // Clock and Reset
    input  logic                  clk_16,
    input  logic                  clk_ser,
    input  logic                  rst_n,
    
    // Control
    input  logic                  enable,
    
    // Input (clk_ser domain)
    input  logic                  s_serial_in,
    input  logic                  s_serial_valid,
    
    // Output (clk_16 domain)
    output logic [OUT_WIDTH-1:0]  prbs_data_out,
    output logic                  d_serial_valid_out
);

    //==========================================================================
    // Local Parameters
    //==========================================================================
    localparam int BIT_CNT_WIDTH = $clog2(OUT_WIDTH);
    
    //==========================================================================
    // Internal Signals - clk_ser domain
    //==========================================================================
    logic [OUT_WIDTH-1:0]         shift_reg;
    logic [BIT_CNT_WIDTH-1:0]     bit_count;
    logic [OUT_WIDTH-1:0]         data_hold_current;
    logic [OUT_WIDTH-1:0]         data_hold_current1;
    logic [OUT_WIDTH-1:0]         data_hold_stable;
    logic                         data_ready_toggle;
    
    logic                         enable_sync_ff1;
    logic                         enable_sync_ff2;
    logic                         enable_clk_ser;
    
    //==========================================================================
    // Internal Signals - clk_16 domain
    //==========================================================================
    logic                         data_ready_sync_ff1;
    logic                         data_ready_sync_ff2;
    logic                         data_ready_sync_prev;
    logic                         valid_pulse;
    logic [OUT_WIDTH-1:0]         data_captured_sync;
    
    //==========================================================================
    // Enable Synchronizer (clk_ser domain)
    //==========================================================================
    always_ff @(posedge clk_ser or negedge rst_n) begin
        if (!rst_n) begin
            enable_sync_ff1 <= 1'b0;
            enable_sync_ff2 <= 1'b0;
        end else begin
            enable_sync_ff1 <= enable;
            enable_sync_ff2 <= enable_sync_ff1;
        end
    end
    
    assign enable_clk_ser = enable_sync_ff2;
    
    //==========================================================================
    // Shift Register and Deserialization (clk_ser domain)
    //==========================================================================
    always_ff @(posedge clk_ser or negedge rst_n) begin
        if (!rst_n) begin
            shift_reg          <= {OUT_WIDTH{1'b0}};
            bit_count          <= {BIT_CNT_WIDTH{1'b0}};
            data_hold_current  <= {OUT_WIDTH{1'b0}};
            data_hold_current1 <= {OUT_WIDTH{1'b0}};
            data_hold_stable   <= {OUT_WIDTH{1'b0}};
            data_ready_toggle  <= 1'b0;
        end else if (enable_clk_ser && s_serial_valid) begin
            // Shift in new bit
            shift_reg <= {shift_reg[OUT_WIDTH-2:0], s_serial_in};
            bit_count <= bit_count + 1'b1;
            
            // When complete word is received
            if (bit_count == (OUT_WIDTH - 1)) begin
                // Capture new word into current buffer
                data_hold_current  <= {shift_reg[OUT_WIDTH-2:0], s_serial_in};
                // Move previous word to intermediate buffer
                data_hold_current1 <= data_hold_current;
                // Move intermediate to stable buffer (guaranteed stable)
                data_hold_stable   <= data_hold_current1;
                // Toggle ready flag
                data_ready_toggle  <= ~data_ready_toggle;
                // Reset bit counter
                bit_count          <= {BIT_CNT_WIDTH{1'b0}};
            end
        end
    end
    
    //==========================================================================
    // Data Ready Toggle Synchronizer (clk_ser -> clk_16)
    // 2-FF synchronizer for toggle signal
    //==========================================================================
    always_ff @(posedge clk_16 or negedge rst_n) begin
        if (!rst_n) begin
            data_ready_sync_ff1  <= 1'b0;
            data_ready_sync_ff2  <= 1'b0;
            data_ready_sync_prev <= 1'b0;
        end else begin
            data_ready_sync_ff1  <= data_ready_toggle;
            data_ready_sync_ff2  <= data_ready_sync_ff1;
            data_ready_sync_prev <= data_ready_sync_ff2;
        end
    end
    
    // Edge detector - detects any toggle (both rising and falling edges)
    assign valid_pulse = data_ready_sync_ff2 ^ data_ready_sync_prev;
    
    //==========================================================================
    // Data Capture (clk_16 domain)
    // Sample from stable buffer when valid pulse fires
    //==========================================================================
    always_ff @(posedge clk_16 or negedge rst_n) begin
        if (!rst_n) begin
            data_captured_sync <= {OUT_WIDTH{1'b0}};
        end else begin
            if (valid_pulse) begin
                data_captured_sync <= data_hold_stable;
            end
        end
    end
    
    //==========================================================================
    // Output Register (clk_16 domain)
    //==========================================================================
    always_ff @(posedge clk_16 or negedge rst_n) begin
        if (!rst_n) begin
            prbs_data_out      <= {OUT_WIDTH{1'b0}};
            d_serial_valid_out <= 1'b0;
        end else begin
            if (valid_pulse) begin
                prbs_data_out      <= data_captured_sync;
                d_serial_valid_out <= 1'b1;
            end else begin
                d_serial_valid_out <= 1'b0;
            end
        end
    end
    
    //==========================================================================
    // Assertions
    //==========================================================================
    // synthesis translate_off
    initial begin
        assert (OUT_WIDTH > 0) 
            else $error("OUT_WIDTH must be greater than 0");
        assert (OUT_WIDTH <= 32)
            else $error("OUT_WIDTH must be <= 32 for current implementation");
    end
    // synthesis translate_on

endmodule
