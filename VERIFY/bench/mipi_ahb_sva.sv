// mipi_ahb_sva: AHB-Lite protocol checks on the DUT's AHB slave ports.
// Bound to the DUT ports in top.sv, so it checks the bus with either master.
module mipi_ahb_sva (
  input logic        hclk,
  input logic        hresetn,
  input logic [1:0]  htrans,
  input logic [31:0] haddr,
  input logic        hwrite,
  input logic [2:0]  hsize,
  input logic [2:0]  hburst,
  input logic [31:0] hwdata,
  input logic [31:0] hrdata,
  input logic        hready,
  input logic [1:0]  hresp);

localparam logic [1:0] IDLE = 2'b00, BUSY = 2'b01, NONSEQ = 2'b10, SEQ = 2'b11;
localparam logic [1:0] OKAY = 2'b00;
localparam logic [2:0] WORD = 3'b010;

// Not checked, because this RTL cannot produce them: BUSY (only SINGLE transfers are
// used) and wait states (the slave ties HREADY to 1). Assertions on those would only
// ever pass vacuously.

// a transfer (NONSEQ or SEQ) is in its address phase
wire active = (htrans === NONSEQ) || (htrans === SEQ);

default clocking cb @(posedge hclk); endclocking
default disable iff (!hresetn);

// a transfer after IDLE always starts with NONSEQ
AHB_A1 : assert property(($past(htrans) === IDLE && htrans !== IDLE && !$isunknown(htrans)) |-> htrans == NONSEQ)
  else $error("AHB: transfer after IDLE did not start with NONSEQ");

// address and control known during a transfer
AHB_A2 : assert property(active |-> !$isunknown({haddr, hwrite, hsize, hburst}))
  else $error("AHB: X/Z on HADDR/HWRITE/HSIZE/HBURST in an address phase");

// write data known at the end of the data phase
AHB_A3 : assert property((active && hwrite && hready) |=> !$isunknown(hwdata))
  else $error("AHB: X/Z on HWDATA in a write data phase");

// read data known at the end of the data phase
AHB_A4 : assert property((active && !hwrite && hready) |=> !$isunknown(hrdata))
  else $error("AHB: X/Z on HRDATA in a read data phase");

// 32-bit transfers are word aligned
AHB_A5 : assert property((active && hsize == WORD) |-> haddr[1:0] == 2'b00)
  else $error("AHB: word transfer to an unaligned address");

// this slave never returns an error response
AHB_A6 : assert property(hready |-> hresp == OKAY)
  else $error("AHB: HRESP is not OKAY");

// transfers stay inside the DSI register map 0x4000_0000 .. 0x4000_0030
AHB_A7 : assert property(active |-> haddr inside {[32'h4000_0000 : 32'h4000_0030]})
  else $error("AHB: access outside the DSI register map: %08h", haddr);

// no transfer starts in the cycle reset is released
AHB_A8 : assert property(@(posedge hclk) disable iff (1'b0) $rose(hresetn) |-> !active)
  else $error("AHB: transfer started in the reset release cycle");

C_AHB_WRITE         : cover property(active && hwrite);
C_AHB_READ          : cover property(active && !hwrite);
`ifndef MIPI_OWN_AHB
// only the VIP issues transfers back to back (the own agent leaves an idle cycle),
// which also exercises the DUT's read-after-write bypass
C_AHB_BACK_TO_BACK  : cover property(active ##1 active);
C_AHB_WRITE_THEN_RD : cover property((active && hwrite) ##1 (active && !hwrite && haddr == $past(haddr)));
`endif

endmodule
