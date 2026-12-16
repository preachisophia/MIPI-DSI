// AHB master is chosen at compile time:
//   default            : Synopsys AHB VIP (make AHB=vip)
//   +define+MIPI_OWN_AHB : testbench's own ahb_agent (make AHB=own)
`ifndef MIPI_OWN_AHB
`include "svt_ahb_if.svi"
`endif
`include "uvm_pkg.sv"
`ifndef MIPI_OWN_AHB
`include "svt_ahb.uvm.pkg"
`include "svt_ahb_port_defines.svi"
`endif

`include "mipi_ahb_sva.sv"

module top;

import uvm_pkg::*;
`ifndef MIPI_OWN_AHB
/** Import the SVT UVM Package */
import svt_uvm_pkg::*;
/** Import the AHB VIP */
import svt_ahb_uvm_pkg::*;
`endif

//MIPI PACKAGE
import mipi_pkg::*;

bit hrstn;

bit h_clk;
bit d_clk;

initial
begin
h_clk=0;
forever #5 h_clk  =~h_clk;//100MHz (10 time-unit period)
end

initial
begin
hrstn<=0;
@(negedge h_clk);
hrstn<=1;
end

`ifdef MIPI_OWN_AHB
/** Own AHB agent interface */
ahb_if a_if(h_clk, hrstn);
`else
/** VIP Interface instance representing the AHB system */
svt_ahb_if h_if();
assign h_if.hclk = h_clk;
/**Assign the reset pin from the reset interface to the reset pins from the VIP interface**/
assign h_if.hresetn =hrstn;

assign h_if.master_if[0].hgrant =1;
`endif

dc_if  d_if(h_clk);
ppi_if p_if();

//DUT INSTANTIATION
dsi #(1920,1080) DUT  // FRAME_LENGTH = widest line (FULL_HD) 
  	 (
`ifdef MIPI_OWN_AHB
          .haddr(a_if.haddr),
          .hwrite(a_if.hwrite),
          .hsize(a_if.hsize),
          .hburst(a_if.hburst),
          .htrans(a_if.htrans),
          .hwdata(a_if.hwdata),
          .hprot(a_if.hprot),
          .hresp(a_if.hresp),
          .hready(a_if.hready),
          .hrdata(a_if.hrdata),
`else
          .haddr(h_if.master_if[0].haddr),
  	  .hwrite(h_if.master_if[0].hwrite),
          .hsize(h_if.master_if[0].hsize),
          .hburst(h_if.master_if[0].hburst),
          .htrans(h_if.master_if[0].htrans),
          .hwdata(h_if.master_if[0].hwdata),
          .hprot(h_if.master_if[0].hprot),
          .hresp(h_if.hresp_bus),
  	  .hready(h_if.hready_bus),
	  .hrdata(h_if.hrdata_bus),
`endif

          .pixel_data(d_if.pixel_data),
  	  .data_valid(d_if.data_valid),
          .hsync(d_if.hsync),
  	  .vsync(d_if.vsync),

          .pclk(h_clk),
          .dsi_clk(p_if.d_clk),
          .dsi_rst(hrstn),

          .ppi_data_lane0(p_if.ppi_data_lane0),
          .ppi_data_lane1(p_if.ppi_data_lane1),
          .ppi_data_lane2(p_if.ppi_data_lane2),
          .ppi_data_lane3(p_if.ppi_data_lane3),
          .ppi_lane0_en(p_if.ppi_lane0_en),
          .ppi_lane1_en(p_if.ppi_lane1_en),
          .ppi_lane2_en(p_if.ppi_lane2_en),
          .ppi_lane3_en(p_if.ppi_lane3_en));
			
initial
begin
`ifdef MIPI_OWN_AHB
uvm_config_db#(virtual ahb_if)::set(null,"*","ahb_if",a_if);
`else
uvm_config_db#(virtual svt_ahb_if)::set(null,"*","vif",h_if);
`endif
uvm_config_db#(virtual dc_if)::set(null,"*","dc_if",d_if);
uvm_config_db#(virtual ppi_if)::set(null,"*","ppi_if",p_if);
run_test();
end

initial
begin
if($test$plusargs("ENABLE_DUMP"))
 begin
    `ifdef XCELIUM
       $shm_open("waves.shm", 1);
       $shm_probe("ASCTF");
    `else
       $fsdbDumpfile("./mydump.fsdb");
       $fsdbDumpvars; 
    `endif
 end
end
assign d_if.rstn = hrstn;

//===============================================================================
// ASSERTIONS
//===============================================================================
// AHB protocol: one checker on the DUT's own AHB ports, so it checks the bus with
// either master (Synopsys VIP or own agent). DC rules live in dc_if, lane rules in
// ppi_if. The checks below need DUT internals (white box).

mipi_ahb_sva u_ahb_sva (
  .hclk   (h_clk),
  .hresetn(hrstn),
  .htrans (DUT.htrans),
  .haddr  (DUT.haddr),
  .hwrite (DUT.hwrite),
  .hsize  (DUT.hsize),
  .hburst (DUT.hburst),
  .hwdata (DUT.hwdata),
  .hrdata (DUT.hrdata),
  .hready (DUT.hready),
  .hresp  (DUT.hresp));

// every closed video line (line_fifo raises fifo_done) is packed into a packet
property p_line_to_packet;
  @(posedge p_if.d_clk) $rose(DUT.fifo_done) |-> ##[1:64] DUT.packet_done;
endproperty
A_LINE_TO_PACKET : assert property(p_line_to_packet)
  else $error("DUT: line closed (fifo_done) but no packet_done within 64 dsi_clk cycles");

// packet_done is a single-cycle pulse
property p_packet_done_pulse;
  @(posedge p_if.d_clk) DUT.packet_done |=> !DUT.packet_done;
endproperty
A_PACKET_DONE_PULSE : assert property(p_packet_done_pulse)
  else $error("DUT: packet_done high for more than one dsi_clk cycle");

C_LINE_CLOSED : cover property(@(posedge p_if.d_clk) $rose(DUT.fifo_done));
C_PACKET_DONE : cover property(@(posedge p_if.d_clk) DUT.packet_done);

endmodule
