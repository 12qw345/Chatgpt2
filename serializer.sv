//==============================================================================
// Module: serializer
// Description: Parallel-to-serial converter with clock domain crossing
//              Converts 16-bit parallel data to serial output
//==============================================================================

module serializer #(
    parameter int OUT_WIDTH = 16
) (
    // Clock and Reset
    input  logic                  clk_16,
    input  logic                  clk_ser,
    input  logic                  rst_n,
    
    // Control
    input  logic                  enable,
    
    // Input (clk_16 domain)
    input  logic                  valid_in,
    input  logic [OUT_WIDTH-1:0]  prbs_data_in,
    
    // Output (clk_ser domain)
    output logic                  serial_out,
    output logic                  s_serial_valid
);

    //==========================================================================
    // Local Parameters
    //==========================================================================
    localparam int BIT_CNT_WIDTH = $clog2(OUT_WIDTH);
    
    //==========================================================================
    // Internal Signals - clk_16 domain
    //==========================================================================
    logic                         load_flag;
    logic [OUT_WIDTH-1:0]         data_stable;
    
    //==========================================================================
    // Internal Signals - clk_ser domain
    //==========================================================================
    logic                         load_flag_sync_ff1;
    logic                         load_flag_sync_ff2;
    logic                         load_flag_sync_prev;
    logic                         load_pulse;
    
    logic [OUT_WIDTH-1:0]         data_stable_sync_ff1;
    logic [OUT_WIDTH-1:0]         data_stable_sync_ff2;
    
    logic [OUT_WIDTH-1:0]         shift_reg;
    logic [BIT_CNT_WIDTH-1:0]     bit_cnt;
    
    logic                         enable_sync_ff1;
    logic                         enable_sync_ff2;
    logic                         enable_clk_ser;
    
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
    // Load Flag Toggle (clk_16 domain)
    // Toggles when new data is valid
    //==========================================================================
    always_ff @(posedge clk_16 or negedge rst_n) begin
        if (!rst_n) begin
            load_flag   <= 1'b0;
            data_stable <= {OUT_WIDTH{1'b0}};
        end else begin
            if (valid_in) begin
                load_flag   <= ~load_flag;
                data_stable <= prbs_data_in;
            end
        end
    end
    
    //==========================================================================
    // Load Flag Synchronizer (clk_16 -> clk_ser)
    // 2-FF synchronizer for toggle signal
    //==========================================================================
    always_ff @(posedge clk_ser or negedge rst_n) begin
        if (!rst_n) begin
            load_flag_sync_ff1  <= 1'b0;
            load_flag_sync_ff2  <= 1'b0;
            load_flag_sync_prev <= 1'b0;
        end else begin
            load_flag_sync_ff1  <= load_flag;
            load_flag_sync_ff2  <= load_flag_sync_ff1;
            load_flag_sync_prev <= load_flag_sync_ff2;
        end
    end
    
    // Edge detector - detects any toggle (both rising and falling edges)
    assign load_pulse = load_flag_sync_ff2 ^ load_flag_sync_prev;
    
    //==========================================================================
    // Data Synchronizer (clk_16 -> clk_ser)
    // Multi-bit CDC - data is held stable in clk_16 domain
    //==========================================================================
    always_ff @(posedge clk_ser or negedge rst_n) begin
        if (!rst_n) begin
            data_stable_sync_ff1 <= {OUT_WIDTH{1'b0}};
            data_stable_sync_ff2 <= {OUT_WIDTH{1'b0}};
        end else begin
            data_stable_sync_ff1 <= data_stable;
            data_stable_sync_ff2 <= data_stable_sync_ff1;
        end
    end
    
    //==========================================================================
    // Shift Register and Serialization Logic (clk_ser domain)
    //==========================================================================
    always_ff @(posedge clk_ser or negedge rst_n) begin
        if (!rst_n) begin
            shift_reg      <= {OUT_WIDTH{1'b0}};
            bit_cnt        <= {BIT_CNT_WIDTH{1'b0}};
            serial_out     <= 1'b0;
            s_serial_valid <= 1'b0;
        end else if (enable_clk_ser) begin
            if (load_pulse) begin
                // Load new data
                shift_reg      <= data_stable_sync_ff2;
                bit_cnt        <= {BIT_CNT_WIDTH{1'b0}};
                serial_out     <= data_stable_sync_ff2[OUT_WIDTH-1];
                s_serial_valid <= 1'b1;
            end else if (s_serial_valid) begin
                if (bit_cnt < (OUT_WIDTH - 1)) begin
                    // Shift out next bit
                    shift_reg  <= {shift_reg[OUT_WIDTH-2:0], 1'b0};
                    serial_out <= shift_reg[OUT_WIDTH-2];
                    bit_cnt    <= bit_cnt + 1'b1;
                end else begin
                    // Done serializing
                    s_serial_valid <= 1'b0;
                    bit_cnt        <= {BIT_CNT_WIDTH{1'b0}};
                end
            end
        end else begin
            s_serial_valid <= 1'b0;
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
