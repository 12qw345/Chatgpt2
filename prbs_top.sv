//==============================================================================
// Module: prbs_top
// Description: Top-level module integrating PRBS generator, checker, and serdes
//==============================================================================

module prbs_top #(
    parameter int WIDTH     = 32,
    parameter int OUT_WIDTH = 16
) (
    // Clock and Reset
    input  logic                  clk_32,
    input  logic                  clk_16,
    input  logic                  clk_ser,
    input  logic                  rst_n,
    
    // Control Signals
    input  logic                  gen_enable,
    input  logic                  chk_enable,
    input  logic                  serdes_enable,
    
    // Generator Configuration
    input  logic [WIDTH-1:0]      seed,
    
    // Checker Configuration
    input  logic                  loadseed,
    input  logic [OUT_WIDTH-1:0]  prbs_corrupted,
    
    // Generator Outputs
    output logic [OUT_WIDTH-1:0]  prbs16_out,
    output logic                  valid_out,
    
    // Serializer Outputs
    output logic                  serial_out,
    output logic                  s_serial_valid,
    
    // Deserializer Outputs
    output logic [OUT_WIDTH-1:0]  prbs_data_out,
    output logic                  d_serial_valid_out,
    
    // Checker Outputs
    output logic [OUT_WIDTH-1:0]  error_cnt,
    output logic                  error
);

    //==========================================================================
    // PRBS Generator Instance
    //==========================================================================
    prbs_generator #(
        .WIDTH     (WIDTH),
        .OUT_WIDTH (OUT_WIDTH)
    ) u_prbs_generator (
        .clk_32     (clk_32),
        .clk_16     (clk_16),
        .rst_n      (rst_n),
        .enable     (gen_enable),
        .seed       (seed),
        .prbs16_out (prbs16_out),
        .valid_out  (valid_out)
    );
    
    //==========================================================================
    // PRBS Checker Instance
    //==========================================================================
    prbs_checker #(
        .WIDTH     (WIDTH),
        .OUT_WIDTH (OUT_WIDTH)
    ) u_prbs_checker (
        .clk_32    (clk_32),
        .clk_16    (clk_16),
        .rst_n     (rst_n),
        .enable    (chk_enable),
        .loadseed  (loadseed),
        .prbs_in   (prbs_corrupted),
        .error_cnt (error_cnt),
        .error     (error)
    );
    
    //==========================================================================
    // Serializer Instance
    //==========================================================================
    serializer #(
        .OUT_WIDTH (OUT_WIDTH)
    ) u_serializer (
        .clk_16        (clk_16),
        .clk_ser       (clk_ser),
        .rst_n         (rst_n),
        .enable        (serdes_enable),
        .valid_in      (valid_out),
        .prbs_data_in  (prbs16_out),
        .serial_out    (serial_out),
        .s_serial_valid(s_serial_valid)
    );
    
    //==========================================================================
    // Deserializer Instance
    //==========================================================================
    deserializer #(
        .OUT_WIDTH (OUT_WIDTH)
    ) u_deserializer (
        .clk_16             (clk_16),
        .clk_ser            (clk_ser),
        .rst_n              (rst_n),
        .enable             (serdes_enable),
        .s_serial_in        (serial_out),
        .s_serial_valid     (s_serial_valid),
        .prbs_data_out      (prbs_data_out),
        .d_serial_valid_out (d_serial_valid_out)
    );
    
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
