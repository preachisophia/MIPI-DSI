interface ppi_if();
bit d_clk;
//OUTPUT
logic [7:0] ppi_data_lane0;
logic [7:0] ppi_data_lane1;
logic [7:0] ppi_data_lane2;
logic [7:0] ppi_data_lane3;
logic       ppi_lane0_en;
logic       ppi_lane1_en;
logic       ppi_lane2_en;
logic       ppi_lane3_en;

clocking ppi_mon_cb@(posedge d_clk);
default input #1 output #1;
input ppi_data_lane0, ppi_data_lane1,ppi_data_lane2,ppi_data_lane3,ppi_lane0_en,
ppi_lane1_en,ppi_lane2_en,ppi_lane3_en;
endclocking

modport ppi_mon_mp(clocking ppi_mon_cb);

// enables as a vector, 1 only where the lane is really enabled (X counts as off)
wire [3:0] en = {ppi_lane3_en === 1'b1, ppi_lane2_en === 1'b1, ppi_lane1_en === 1'b1, ppi_lane0_en === 1'b1};

//---------------------------------------------------------------- ASSERTIONS
// PPI_A2..A5: a lane carries known data whenever it is enabled
PPI_A2 : assert property(@(posedge d_clk) en[0] |-> !$isunknown(ppi_data_lane0))
  else $error("PPI: lane 0 enabled with X/Z data");
PPI_A3 : assert property(@(posedge d_clk) en[1] |-> !$isunknown(ppi_data_lane1))
  else $error("PPI: lane 1 enabled with X/Z data");
PPI_A4 : assert property(@(posedge d_clk) en[2] |-> !$isunknown(ppi_data_lane2))
  else $error("PPI: lane 2 enabled with X/Z data");
PPI_A5 : assert property(@(posedge d_clk) en[3] |-> !$isunknown(ppi_data_lane3))
  else $error("PPI: lane 3 enabled with X/Z data");

// PPI_A6: lanes are used from lane 0 upwards (the byte stream is round-robin from lane 0)
PPI_A6 : assert property(@(posedge d_clk) en inside {4'b0000, 4'b0001, 4'b0011, 4'b0111, 4'b1111})
  else $error("PPI: lane enables %04b are not contiguous from lane 0", en);

// PPI_A7: when lane 0 stops, every lane stops (lane 0 carries the first byte of every beat)
PPI_A7 : assert property(@(posedge d_clk) ($past(en[0]) && !en[0]) |-> en == 4'b0000)
  else $error("PPI: lane 0 stopped while lanes %04b are still enabled", en);

// PPI_A8: within a transmission the number of lanes only drops on the last beat,
// after which everything stops
PPI_A8 : assert property(@(posedge d_clk) ($past(en) != 4'b0000 && en != 4'b0000 && en != $past(en))
                                           |=> en == 4'b0000)
  else $error("PPI: lane count changed in the middle of a transmission");

//---------------------------------------------------------------- COVER
PPI_C1 : cover property(@(posedge d_clk) en == 4'b0001);
PPI_C2 : cover property(@(posedge d_clk) en == 4'b0011);
PPI_C3 : cover property(@(posedge d_clk) en == 4'b0111);
PPI_C4 : cover property(@(posedge d_clk) en == 4'b1111);
// last beat with fewer lanes than the rest of the transmission
PPI_C5 : cover property(@(posedge d_clk) $past(en) == 4'b1111 && en inside {4'b0001, 4'b0011, 4'b0111});
PPI_C6 : cover property(@(posedge d_clk) $past(en) == 4'b0011 && en == 4'b0001);

endinterface
