// dsi_cfg: what the AHB set-up sequence programmed into the DUT.
// ahb_seqs::dsi_setup() fills it, the scoreboard reads it to know the expected
// data identifier, word count and number of active lanes.
class dsi_cfg extends uvm_object;

`uvm_object_utils(dsi_cfg)

bit [31:0] dsi_cmd;    // [8:1] data identifier
bit [31:0] dsi_lng;    // [16:1] word count (payload bytes per line)
bit [31:0] dsi_ctrl0;  // [1:0]  active lanes - 1
bit        programmed; // set once dsi_setup() has run

function new(string name="dsi_cfg");
super.new(name);
endfunction

function bit [7:0]  di();    return dsi_cmd[8:1];          endfunction
function bit [15:0] wc();    return dsi_lng[16:1];         endfunction
function int        lanes(); return dsi_ctrl0[1:0] + 1;    endfunction

function string convert2string();
return $sformatf("DI=%02h WC=%0d lanes=%0d",di(),wc(),lanes());
endfunction

endclass
