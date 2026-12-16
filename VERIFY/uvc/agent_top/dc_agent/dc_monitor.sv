// dc_monitor: rebuilds video lines from the DC interface.
// One dc_xtn per line, written when data_valid falls: the pixels of the line,
// its frame and line number, and the width of the last VSYNC and HSYNC pulses.
class dc_monitor extends uvm_monitor;

`uvm_component_utils(dc_monitor)

virtual dc_if.dc_mon_mp vif;
dc_cfg	      d_cfg;

uvm_analysis_port #(dc_xtn) dc_port;

bit [23:0] line_q[$];   // pixels of the line being received
int frame_no = -1;      // becomes 0 at the end of the first VSYNC pulse
int line_no;
int vs_cnt, hs_cnt;     // running pulse widths
int vs_width, hs_width; // last completed pulse widths
bit prev_vs, prev_hs, prev_dv;
int unsigned lines_seen;

function new(string name="dc_monitor", uvm_component parent);
super.new(name, parent);
endfunction

function void build_phase(uvm_phase phase);
super.build_phase(phase);
dc_port=new("dc_port",this);
if(!uvm_config_db#(dc_cfg)::get(this,"","dc_cfg",d_cfg))
`uvm_fatal("DC_MONITOR","VIF GETTING FAILED")
endfunction

function void connect_phase(uvm_phase phase);
super.connect_phase(phase);
 vif = d_cfg.vif;
endfunction

task run_phase(uvm_phase phase);
super.run_phase(phase);
forever
begin
	@(vif.dc_mon_cb);
	collect_data();
end
endtask

function void collect_data();
bit vs = (vif.dc_mon_cb.vsync      === 1'b1);
bit hs = (vif.dc_mon_cb.hsync      === 1'b1);
bit dv = (vif.dc_mon_cb.data_valid === 1'b1);

// VSYNC: a new frame starts when the pulse ends
if(vs) vs_cnt++;
else if(prev_vs)
begin
	vs_width = vs_cnt;
	vs_cnt   = 0;
	frame_no++;
	line_no  = 0;
end

// HSYNC pulse width
if(hs) hs_cnt++;
else if(prev_hs)
begin
	hs_width = hs_cnt;
	hs_cnt   = 0;
end

// active video: collect pixels, close the line when data_valid falls
if(dv)
	line_q.push_back(vif.dc_mon_cb.pixel_data);
else if(prev_dv)
	write_line();

prev_vs = vs;
prev_hs = hs;
prev_dv = dv;
endfunction

function void write_line();
dc_xtn d_xh = dc_xtn::type_id::create("d_xh");
d_xh.pixel_data = line_q;
d_xh.frame_no   = frame_no;
d_xh.line_no    = line_no;
d_xh.vs_width   = vs_width;
d_xh.hs_width   = hs_width;
`uvm_info("DC_MON",$sformatf("frame %0d line %0d: %0d pixels (VSYNC %0d, HSYNC %0d cycles)",
          frame_no,line_no,line_q.size(),vs_width,hs_width),UVM_HIGH)
dc_port.write(d_xh);
line_no++;
lines_seen++;
line_q.delete();
endfunction

function void report_phase(uvm_phase phase);
super.report_phase(phase);
`uvm_info("DC_MON",$sformatf("video lines observed: %0d",lines_seen),UVM_LOW)
endfunction

endclass
