interface dc_if(input bit p_clk);

//INPUT
// Idle (0) from time 0: line_fifo in the DUT has no reset, and an X on data_valid
// before the driver starts is taken as active video, which made the DUT send a
// phantom packet of X bytes ahead of the first real line.
logic [23:0] pixel_data = '0;
logic 	     data_valid = 1'b0;
logic 	     hsync      = 1'b0;
logic        vsync      = 1'b0;
logic        rstn;   // assigned in top, used by the assertions

clocking dc_drv_cb@(posedge p_clk);
default input #1 output #1;
output pixel_data,data_valid,hsync,vsync;
endclocking

clocking dc_mon_cb@(posedge p_clk);
default input #1 output #1;
input  pixel_data,data_valid,hsync,vsync;
endclocking

modport dc_drv_mp(clocking dc_drv_cb);
modport dc_mon_mp(clocking dc_mon_cb);

//---------------------------------------------------------------- ASSERTIONS
// DC_A1: pixel data is known whenever it is valid (0x000000 is a legal black pixel)
property p_pix_known;
  @(posedge p_clk) disable iff(!rstn)
  (data_valid === 1'b1) |-> !$isunknown(pixel_data);
endproperty
DC_A1 : assert property(p_pix_known)
  else $error("DC: data_valid is high but pixel_data has X/Z");

// DC_A2: after VSYNC ends, the first line's HSYNC follows within the vertical back porch
property p_vsync_then_hsync;
  @(posedge p_clk) disable iff(!rstn)
  ($past(vsync) === 1'b1 && vsync === 1'b0) |-> ##[1:32] (hsync === 1'b1);
endproperty
DC_A2 : assert property(p_vsync_then_hsync)
  else $error("DC: no HSYNC within 32 cycles after VSYNC");

// DC_A3 / DC_A4: no active video during a sync pulse
property p_no_pixels_in_hsync;
  @(posedge p_clk) disable iff(!rstn)
  (hsync === 1'b1) |-> (data_valid !== 1'b1);
endproperty
DC_A3 : assert property(p_no_pixels_in_hsync)
  else $error("DC: data_valid high during HSYNC");

property p_no_pixels_in_vsync;
  @(posedge p_clk) disable iff(!rstn)
  (vsync === 1'b1) |-> (data_valid !== 1'b1);
endproperty
DC_A4 : assert property(p_no_pixels_in_vsync)
  else $error("DC: data_valid high during VSYNC");

C_DC_FRAME : cover property(@(posedge p_clk) disable iff(!rstn) $rose(vsync));
C_DC_LINE  : cover property(@(posedge p_clk) disable iff(!rstn) $fell(data_valid));
C_DC_BLACK : cover property(@(posedge p_clk) disable iff(!rstn) data_valid && pixel_data == 24'h000000);

endinterface
