// ============================================================================
// Amazon FPGA Hardware Development Kit
//
// Copyright 2024 Amazon.com, Inc. or its affiliates. All Rights Reserved.
//
// Licensed under the Amazon Software License (the "License"). You may not use
// this file except in compliance with the License. A copy of the License is
// located at
//
//    http://aws.amazon.com/asl/
//
// or in the "license" file accompanying this file. This file is distributed on
// an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, express or
// implied. See the License for the specific language governing permissions and
// limitations under the License.
// ============================================================================


//====================================================================================
// Top level module file for cl_connectal
//====================================================================================

module cl_connectal#(
  parameter EN_DDR = 1,
  parameter EN_HBM = 0
) (
  `include "cl_ports.vh"
);

`include "cl_id_defines.vh" // CL ID defines required for all examples
`include "cl_connectal_defines.vh"

`include "unused_dma_pcis_template.inc"
`include "unused_cl_sda_template.inc"

//=============================================================================
// GLOBALS
//=============================================================================

  always_comb begin
    cl_sh_flr_done    = 'b1;
    cl_sh_status0     = 'b0;
    cl_sh_status1     = 'b0;
    cl_sh_status2     = 'b0;
    cl_sh_id0         = `CL_SH_ID0;
    cl_sh_id1         = `CL_SH_ID1;
    cl_sh_status_vled = 'b0;
    cl_sh_dma_wr_full = 'b0;
    cl_sh_dma_rd_full = 'b0;
  end

//=============================================================================
// SH_DDR
//=============================================================================

  // internal signals
  logic ddr_clk;
  (* dont_touch = "true" *) logic pipe_rst_n;
  logic pre_sync_rst_n;
  (* dont_touch = "true" *) logic sync_rst_n;

  // end internal signals

  assign ddr_clk = clk_main_a0;

  // reset synchronizer
  lib_pipe #(.WIDTH(1), .STAGES(4)) PIPE_RST_N(
    .clk(ddr_clk), .rst_n(1'b1), .in_bus(rst_main_n), .out_bus(pipe_rst_n)
  );

  always_ff @(negedge pipe_rst_n or posedge ddr_clk)
    if (!pipe_rst_n) begin
      pre_sync_rst_n <= 0;
      sync_rst_n <= 0;
    end else begin
      pre_sync_rst_n <= 1;
      sync_rst_n <= pre_sync_rst_n;
    end

  // flop stat inputs
  logic [7:0]  sh_ddr_stat_addr_q;
  logic        sh_ddr_stat_wr_q;
  logic        sh_ddr_stat_rd_q;
  logic [31:0] sh_ddr_stat_wdata_q;

  // flop stat outputs
  logic        sh_ddr_stat_ack_q;
  logic [31:0] sh_ddr_stat_rdata_q;
  logic [7:0]  ddr_sh_stat_int_q;

  localparam NUM_CFG_STGS_CL_DDR_ATG = 8;
  localparam NUM_CFG_STGS_SH_DDR_ATG = 4;

  lib_pipe #(.WIDTH(1+1+8+32), .STAGES(NUM_CFG_STGS_CL_DDR_ATG)) PIPE_DDR_STAT (
    .clk(ddr_clk), .rst_n(sync_rst_n),
	  .in_bus({sh_cl_ddr_stat_wr, sh_cl_ddr_stat_rd, sh_cl_ddr_stat_addr, sh_cl_ddr_stat_wdata}),
	  .out_bus({sh_ddr_stat_wr_q, sh_ddr_stat_rd_q, sh_ddr_stat_addr_q, sh_ddr_stat_wdata_q})
	);


  lib_pipe #(.WIDTH(1+8+32), .STAGES(NUM_CFG_STGS_CL_DDR_ATG)) PIPE_DDR_STAT_ACK (
    .clk(ddr_clk), .rst_n(sync_rst_n),
	  .in_bus({sh_ddr_stat_ack_q, ddr_sh_stat_int_q, sh_ddr_stat_rdata_q}),
	  .out_bus({cl_sh_ddr_stat_ack, cl_sh_ddr_stat_int, cl_sh_ddr_stat_rdata})
	);

  localparam DATA_WIDTH   = 512;
  localparam ADDR_WIDTH   = 64;
  localparam ID_WIDTH     = 16;
  localparam LEN_WIDTH    = 8;
  localparam AXUSER_WIDTH = 1;

  logic [ID_WIDTH-1:0]        cl_sh_ddr_awid;
  logic [ADDR_WIDTH-1:0]      cl_sh_ddr_awaddr;
  logic [LEN_WIDTH-1:0]       cl_sh_ddr_awlen;
  logic [2:0]                 cl_sh_ddr_awsize;
  logic                       cl_sh_ddr_awvalid;
  logic [1:0]                 cl_sh_ddr_awburst;
  logic                       cl_sh_ddr_awuser;
  logic                       cl_sh_ddr_awready; // output

  logic [DATA_WIDTH-1:0]      cl_sh_ddr_wdata;
  logic [(DATA_WIDTH>>3)-1:0] cl_sh_ddr_wstrb;
  logic                       cl_sh_ddr_wlast;
  logic                       cl_sh_ddr_wvalid;
  logic                       cl_sh_ddr_wready; // output

  logic [ID_WIDTH-1:0]        cl_sh_ddr_bid; // output
  logic [1:0]                 cl_sh_ddr_bresp; // output
  logic                       cl_sh_ddr_bvalid; // output
  logic                       cl_sh_ddr_bready;

  logic [ID_WIDTH-1:0]        cl_sh_ddr_arid;
  logic [ADDR_WIDTH-1:0]      cl_sh_ddr_araddr;
  logic [LEN_WIDTH-1:0]       cl_sh_ddr_arlen;
  logic [2:0]                 cl_sh_ddr_arsize;
  logic                       cl_sh_ddr_arvalid;
  logic [1:0]                 cl_sh_ddr_arburst;
  logic                       cl_sh_ddr_aruser;
  logic                       cl_sh_ddr_arready; // output

  logic [ID_WIDTH-1:0]        cl_sh_ddr_rid; // output
  logic [DATA_WIDTH-1:0]      cl_sh_ddr_rdata; // output
  logic [1:0]                 cl_sh_ddr_rresp; // output
  logic                       cl_sh_ddr_rlast; // output
  logic                       cl_sh_ddr_rvalid; // output
  logic                       cl_sh_ddr_rready;

  (* dont_touch = "true" *) logic sh_ddr_sync_rst_n;
  lib_pipe #(.WIDTH(1), .STAGES(4)) SH_DDR_SLC_RST_N (
    .clk(ddr_clk), .rst_n(1'b1), .in_bus(sync_rst_n), .out_bus(sh_ddr_sync_rst_n)
  );

  sh_ddr#(
    .DDR_PRESENT (EN_DDR)
  ) SH_DDR(
    .clk                       (clk_main_a0 ),
    .rst_n                     (sh_ddr_sync_rst_n),
    .stat_clk                  (clk_main_a0 ),
    .stat_rst_n                (sh_ddr_sync_rst_n),
    .CLK_DIMM_DP               (CLK_DIMM_DP ),
    .CLK_DIMM_DN               (CLK_DIMM_DN ),
    .M_ACT_N                   (M_ACT_N     ),
    .M_MA                      (M_MA        ),
    .M_BA                      (M_BA        ),
    .M_BG                      (M_BG        ),
    .M_CKE                     (M_CKE       ),
    .M_ODT                     (M_ODT       ),
    .M_CS_N                    (M_CS_N      ),
    .M_CLK_DN                  (M_CLK_DN    ),
    .M_CLK_DP                  (M_CLK_DP    ),
    .M_PAR                     (M_PAR       ),
    .M_DQ                      (M_DQ        ),
    .M_ECC                     (M_ECC       ),
    .M_DQS_DP                  (M_DQS_DP    ),
    .M_DQS_DN                  (M_DQS_DN    ),
    .cl_RST_DIMM_N             (RST_DIMM_N  ),
    .cl_sh_ddr_axi_awid        (cl_sh_ddr_awid   ),
    .cl_sh_ddr_axi_awaddr      (cl_sh_ddr_awaddr ),
    .cl_sh_ddr_axi_awlen       (cl_sh_ddr_awlen  ),
    .cl_sh_ddr_axi_awsize      (cl_sh_ddr_awsize ),
    .cl_sh_ddr_axi_awvalid     (cl_sh_ddr_awvalid),
    .cl_sh_ddr_axi_awburst     (cl_sh_ddr_awburst),
    .cl_sh_ddr_axi_awuser      (cl_sh_ddr_awuser ),
    .cl_sh_ddr_axi_awready     (cl_sh_ddr_awready),
    .cl_sh_ddr_axi_wdata       (cl_sh_ddr_wdata  ),
    .cl_sh_ddr_axi_wstrb       (cl_sh_ddr_wstrb  ),
    .cl_sh_ddr_axi_wlast       (cl_sh_ddr_wlast  ),
    .cl_sh_ddr_axi_wvalid      (cl_sh_ddr_wvalid ),
    .cl_sh_ddr_axi_wready      (cl_sh_ddr_wready ),
    .cl_sh_ddr_axi_bid         (cl_sh_ddr_bid    ),
    .cl_sh_ddr_axi_bresp       (cl_sh_ddr_bresp  ),
    .cl_sh_ddr_axi_bvalid      (cl_sh_ddr_bvalid ),
    .cl_sh_ddr_axi_bready      (cl_sh_ddr_bready ),
    .cl_sh_ddr_axi_arid        (cl_sh_ddr_arid   ),
    .cl_sh_ddr_axi_araddr      (cl_sh_ddr_araddr ),
    .cl_sh_ddr_axi_arlen       (cl_sh_ddr_arlen  ),
    .cl_sh_ddr_axi_arsize      (cl_sh_ddr_arsize ),
    .cl_sh_ddr_axi_arvalid     (cl_sh_ddr_arvalid),
    .cl_sh_ddr_axi_arburst     (cl_sh_ddr_arburst),
    .cl_sh_ddr_axi_aruser      (cl_sh_ddr_aruser ),
    .cl_sh_ddr_axi_arready     (cl_sh_ddr_arready),
    .cl_sh_ddr_axi_rid         (cl_sh_ddr_rid    ),
    .cl_sh_ddr_axi_rdata       (cl_sh_ddr_rdata  ),
    .cl_sh_ddr_axi_rresp       (cl_sh_ddr_rresp  ),
    .cl_sh_ddr_axi_rlast       (cl_sh_ddr_rlast  ),
    .cl_sh_ddr_axi_rvalid      (cl_sh_ddr_rvalid ),
    .cl_sh_ddr_axi_rready      (cl_sh_ddr_rready ),
    .sh_ddr_stat_bus_addr      (sh_ddr_stat_addr_q ),
    .sh_ddr_stat_bus_wdata     (sh_ddr_stat_wdata_q),
    .sh_ddr_stat_bus_wr        (sh_ddr_stat_wr_q   ),
    .sh_ddr_stat_bus_rd        (sh_ddr_stat_rd_q   ),
    .sh_ddr_stat_bus_ack       (sh_ddr_stat_ack_q  ),
    .sh_ddr_stat_bus_rdata     (sh_ddr_stat_rdata_q),
    .ddr_sh_stat_int           (ddr_sh_stat_int_q  ),
    .sh_cl_ddr_is_ready        ()
  );

//=============================================================================
// VIRTUAL JTAG
//=============================================================================

  always_comb begin
    tdo = 'b0;
  end

//=============================================================================
// HBM MONITOR IO
//=============================================================================

  always_comb begin
    hbm_apb_paddr_1   = 'b0;
    hbm_apb_pprot_1   = 'b0;
    hbm_apb_psel_1    = 'b0;
    hbm_apb_penable_1 = 'b0;
    hbm_apb_pwrite_1  = 'b0;
    hbm_apb_pwdata_1  = 'b0;
    hbm_apb_pstrb_1   = 'b0;
    hbm_apb_pready_1  = 'b0;
    hbm_apb_prdata_1  = 'b0;
    hbm_apb_pslverr_1 = 'b0;

    hbm_apb_paddr_0   = 'b0;
    hbm_apb_pprot_0   = 'b0;
    hbm_apb_psel_0    = 'b0;
    hbm_apb_penable_0 = 'b0;
    hbm_apb_pwrite_0  = 'b0;
    hbm_apb_pwdata_0  = 'b0;
    hbm_apb_pstrb_0   = 'b0;
    hbm_apb_pready_0  = 'b0;
    hbm_apb_prdata_0  = 'b0;
    hbm_apb_pslverr_0 = 'b0;
  end

//=============================================================================
//
//=============================================================================

  always_comb begin
    PCIE_EP_TXP    = 'b0;
    PCIE_EP_TXN    = 'b0;

    PCIE_RP_PERSTN = 'b0;
    PCIE_RP_TXP    = 'b0;
    PCIE_RP_TXN    = 'b0;
  end

  assign cl_sh_pcim_araddr[63:40] = 24'd0;
  assign cl_sh_pcim_awaddr[63:40] = 24'd0;

  mkAwsF1Top awsF1Top(
    .clk_main_a0 (clk_main_a0), // Main clock.  This is the clock for all of the interfaces to the SH
    .clk_extra_a1('b0), // Extra clock A1 (phase aligned to "A" clock group)
    .clk_extra_a2('b0), // Extra clock A2 (phase aligned to "A" clock group)
    .clk_extra_a3('b0), // Extra clock A3 (phase aligned to "A" clock group)

    .clk_extra_b0('b0), // Extra clock B0 (phase aligned to "B" clock group)
    .clk_extra_b1('b0), // Extra clock B1 (phase aligned to "B" clock group)

    .clk_extra_c0('b0), // Extra clock C0 (phase aligned to "C" clock group)
    .clk_extra_c1('b0), // Extra clock C1 (phase aligned to "C" clock group)
    .kernel_rst_n('b1), // Kernel reset (for SDA platform)

    .rst_main_n(rst_main_n), // Reset sync to main clock.

    .sh_cl_flr_assert(sh_cl_flr_assert), // Function level reset assertion.  Level signal that indicates PCIe function level reset is asserted
    // .cl_sh_flr_done(cl_sh_flr_done), // Function level reset done indication.  Must be asserted by CL when done processing functional
    .cl_sh_status0(cl_sh_status0), // Functionality TBD
    .cl_sh_status1(cl_sh_status1), // Functionality TBD
    // .cl_sh_id0(cl_sh_id0),
    // .cl_sh_id1(cl_sh_id1),

    .sh_cl_ctl0(sh_cl_ctl0), // Functionality TBD
    .sh_cl_ctl1(sh_cl_ctl1), // Functionality TBD

    .sh_cl_status_vdip(sh_cl_status_vdip), // Virtual DIP switches.  Controlled through FPGA management PF and tools.
    .cl_sh_status_vled(cl_sh_status_vled), // Virtual LEDs, monitored through FPGA management PF and tools

    .sh_cl_pwr_state(sh_cl_pwr_state), // Power state, 2'b00: Normal, 2'b11: Critical

    .interrupt_apppf_irq_req(cl_sh_apppf_irq_req),
    .interrupt_apppf_irq_ack_ack(sh_cl_apppf_irq_ack),

    //------------------------------------------------------------------------------------------
    // AXI-L maps to any inbound PCIe access through ManagementPF BAR4 for developer's use
    // If the CL is created through  Xilinx’s SDAccel, then this configuration bus
    // would be connected automatically to SDAccel generic logic (SmartConnect, APM etc)
    //------------------------------------------------------------------------------------------

    .ocl_awvalid_v(ocl_cl_awvalid),
    .ocl_awaddr_v (ocl_cl_awaddr ),
    .ocl_awready  (cl_ocl_awready),

    // Write data
    .ocl_wvalid_v (ocl_cl_wvalid),
    .ocl_wdata_v  (ocl_cl_wdata ),
    .ocl_wready   (cl_ocl_wready),

    // Write response
    .ocl_bvalid   (cl_ocl_bvalid),
    .ocl_bresp    (cl_ocl_bresp ),
    .ocl_bready_v (ocl_cl_bready),

    // Read address
    .ocl_arvalid_v(ocl_cl_arvalid),
    .ocl_araddr_v (ocl_cl_araddr ),
    .ocl_arready  (cl_ocl_arready),

    // Read data/response
    .ocl_rvalid   (cl_ocl_rvalid),
    .ocl_rdata    (cl_ocl_rdata ),
    .ocl_rresp    (cl_ocl_rresp ),

    .ocl_rready_v (ocl_cl_rready),

    // pcim
    .pcim_araddr   (cl_sh_pcim_araddr[39:0]),
    // .pcim_arburst  (cl_sh_pcim_arburst     ),
    // .pcim_arcache  (cl_sh_pcim_arcache     ),
    // .pcim_aresetn  (cl_sh_pcim_aresetn     ),
    .pcim_arid     (cl_sh_pcim_arid        ),
    .pcim_arlen    (cl_sh_pcim_arlen       ),
    // .pcim_arlock   (cl_sh_pcim_arlock      ),
    // .pcim_arprot   (cl_sh_pcim_arprot      ),
    // .pcim_arqos    (cl_sh_pcim_arqos       ),
    .pcim_arready_v(sh_cl_pcim_arready     ),
    .pcim_arsize   (cl_sh_pcim_arsize      ),
    .pcim_arvalid  (cl_sh_pcim_arvalid     ),
    // RESERVED: .pcim_extra_aruser(cl_sh_pcim_aruser),

    .pcim_awaddr   (cl_sh_pcim_awaddr[39:0]),
    // .pcim_awburst  (pcim_awburst           ),
    // .pcim_awcache  (pcim_awcache           ),
    .pcim_awid     (cl_sh_pcim_awid        ),
    .pcim_awlen    (cl_sh_pcim_awlen       ),
    // .pcim_awlock   (cl_sh_pcim_awlock      ),
    // .pcim_awprot   (cl_sh_pcim_awprot      ),
    // .pcim_awqos    (cl_sh_pcim_awqos       ),
    .pcim_awready_v(sh_cl_pcim_awready     ),
    .pcim_awsize   (cl_sh_pcim_awsize      ),
    .pcim_awvalid  (cl_sh_pcim_awvalid     ),
    // RESERVED: .pcim_extra_awuser(cl_sh_pcim_awuser),

    .pcim_bid_v    (sh_cl_pcim_bid         ),
    .pcim_bready   (cl_sh_pcim_bready      ),
    .pcim_bresp_v  (sh_cl_pcim_bresp       ),
    .pcim_bvalid_v (sh_cl_pcim_bvalid      ),

    .pcim_rdata_v  (sh_cl_pcim_rdata       ),
    .pcim_rid_v    (sh_cl_pcim_rid         ),
    .pcim_rlast_v  (sh_cl_pcim_rlast       ),
    .pcim_rready   (cl_sh_pcim_rready      ),
    .pcim_rresp_v  (sh_cl_pcim_rresp       ),
    .pcim_rvalid_v (sh_cl_pcim_rvalid      ),

    .pcim_wdata    (cl_sh_pcim_wdata       ),
    // .pcim_wid      (cl_sh_pcim_wid         ), // No longer part of AXI4 spec
    .pcim_wlast    (cl_sh_pcim_wlast       ),
    .pcim_wready_v (sh_cl_pcim_wready      ),
    .pcim_wstrb    (cl_sh_pcim_wstrb       ),
    .pcim_wvalid   (cl_sh_pcim_wvalid      ),

    // DDR
    .pins_araddr   (cl_sh_ddr_araddr ),
    .pins_arid     (cl_sh_ddr_arid   ),
    .pins_arlen    (cl_sh_ddr_arlen  ),
    .pins_arready_v(cl_sh_ddr_arready),
    .pins_arsize   (cl_sh_ddr_arsize ),
    .pins_arburst  (cl_sh_ddr_arburst),
    .pins_arvalid  (cl_sh_ddr_arvalid),

    .pins_awaddr   (cl_sh_ddr_awaddr ),
    .pins_awid     (cl_sh_ddr_awid   ),
    .pins_awlen    (cl_sh_ddr_awlen  ),
    .pins_awready_v(cl_sh_ddr_awready),
    .pins_awsize   (cl_sh_ddr_awsize ),
    .pins_awburst  (cl_sh_ddr_awburst),
    .pins_awvalid  (cl_sh_ddr_awvalid),
    // .pins_awlock(),

    .pins_bid_v    (cl_sh_ddr_bid   ),
    .pins_bready   (cl_sh_ddr_bready),
    .pins_bresp_v  (cl_sh_ddr_bresp ),
    .pins_bvalid_v (cl_sh_ddr_bvalid),

    .pins_rdata_v  (cl_sh_ddr_rdata ),
    .pins_rid_v    (cl_sh_ddr_rid   ),
    .pins_rlast_v  (cl_sh_ddr_rlast ),
    .pins_rready   (cl_sh_ddr_rready),
    .pins_rresp_v  (cl_sh_ddr_rresp ),
    .pins_rvalid_v (cl_sh_ddr_rvalid),

    .pins_wdata    (cl_sh_ddr_wdata ),
    // .pins_wid      (cl_sh_ddr_wid   ),
    .pins_wlast    (cl_sh_ddr_wlast ),
    .pins_wready_v (cl_sh_ddr_wready),
    .pins_wstrb    (cl_sh_ddr_wstrb ),
    .pins_wvalid   (cl_sh_ddr_wvalid)
  );

endmodule // cl_connectal
