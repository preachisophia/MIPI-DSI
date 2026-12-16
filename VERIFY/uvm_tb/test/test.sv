//===============================================================================
// mipi_test: base test
//   build : env, agent configs, and dsi_cfg (what the AHB set-up programs; read by
//           the scoreboard)
//   run   : 1. AHB set-up sequence on e_h.ahb_sqr (registers: DI, WC, lanes)
//           2. DC sequence on the DC sequencer (frames of pixels)
//           3. wait until the scoreboard has compared every line (no fixed delay)
// A test only says which two sequences it uses (make_seqs) or overrides body().
//===============================================================================
class mipi_test extends uvm_test;

`uvm_component_utils(mipi_test)
env	e_h;
env_cfg	e_cfg;
dc_cfg	d_cfg;
ppi_cfg	p_cfg;
dsi_cfg	dsi_c;

bit has_sb=1;
bit has_ahb_agt=1;
bit has_dc_agt=1;
bit has_ppi_agt=1;

ahb_seqs ahb_sqsh;  // register set-up, null = none
dc_seqs  dc_sqsh;   // pixel stream,    null = none

function new(string name="mipi_test",uvm_component parent);
super.new(name,parent);
endfunction

function void build_phase(uvm_phase phase);
super.build_phase(phase);
e_cfg=env_cfg::type_id::create("e_cfg");
d_cfg=dc_cfg::type_id::create("d_cfg");
p_cfg=ppi_cfg::type_id::create("p_cfg");
dsi_c=dsi_cfg::type_id::create("dsi_c");

d_cfg.is_active=UVM_ACTIVE;
p_cfg.is_active=UVM_PASSIVE;

if(!uvm_config_db#(virtual dc_if)::get(this,"","dc_if",d_cfg.vif))
`uvm_fatal("TEST_FILE","DC_IF GETTING FAILD")
e_cfg.d_cfg=d_cfg;
if(!uvm_config_db#(virtual ppi_if)::get(this,"","ppi_if",p_cfg.vif))
`uvm_fatal("TEST_FILE","PPI_IF GETTING FAILD")
e_cfg.p_cfg=p_cfg;

e_cfg.has_sb=has_sb;
e_cfg.has_ahb_agt=has_ahb_agt;
e_cfg.has_dc_agt=has_dc_agt;
e_cfg.has_ppi_agt=has_ppi_agt;

uvm_config_db#(env_cfg)::set(this,"*","env_cfg",e_cfg);
uvm_config_db#(dsi_cfg)::set(null,"*","dsi_cfg",dsi_c);

e_h=env::type_id::create("e_h",this);
make_seqs();
endfunction

// overridden by each test: create ahb_sqsh and dc_sqsh
virtual function void make_seqs();
endfunction

function void end_of_elaboration_phase(uvm_phase phase);
super.end_of_elaboration_phase(phase);
uvm_top.print_topology();
endfunction

// set-up, stimulus, drain; tests with more steps override body()
virtual task body();
if(ahb_sqsh != null) ahb_sqsh.start(e_h.ahb_sqr);
if(dc_sqsh  != null) dc_sqsh.start(e_h.dc_agth.dc_sqrh);
e_h.sb_h.wait_drain();
endtask

task run_phase(uvm_phase phase);
super.run_phase(phase);
if(get_type_name() == "mipi_test")
  return;  // base test: build and connect only
phase.raise_objection(this);
body();
#100ns;
phase.drop_objection(this);
endtask

endclass

//===============================================================================
// Tests that are just "this register set-up + this pixel stream"
//===============================================================================
`define MIPI_TEST(TNAME, AHB_T, DC_T) \
class TNAME extends mipi_test; \
`uvm_component_utils(TNAME) \
function new(string name=`"TNAME`",uvm_component parent); \
super.new(name,parent); \
endfunction \
virtual function void make_seqs(); \
ahb_sqsh = AHB_T::type_id::create("ahb_sqsh"); \
dc_sqsh  = DC_T::type_id::create("dc_sqsh"); \
endfunction \
endclass

// big frames: 4 lanes, WC programmed for the line length
`define MIPI_RES_TEST(TNAME, DC_T, PIXELS) \
class TNAME extends mipi_test; \
`uvm_component_utils(TNAME) \
function new(string name=`"TNAME`",uvm_component parent); \
super.new(name,parent); \
endfunction \
virtual function void make_seqs(); \
ahb_seqs_lane_3 a = ahb_seqs_lane_3::type_id::create("ahb_sqsh"); \
a.set_pixels_per_line(PIXELS); \
ahb_sqsh = a; \
dc_sqsh  = DC_T::type_id::create("dc_sqsh"); \
endfunction \
endclass

// register-only tests: no pixels
`define MIPI_REG_TEST(TNAME, AHB_T) \
class TNAME extends mipi_test; \
`uvm_component_utils(TNAME) \
function new(string name=`"TNAME`",uvm_component parent); \
super.new(name,parent); \
endfunction \
virtual function void make_seqs(); \
ahb_sqsh = AHB_T::type_id::create("ahb_sqsh"); \
endfunction \
endclass

// lanes: 10x3, 2 frames on 1, 2, 3, 4 lanes
`MIPI_TEST(lane_0_test,        ahb_seqs_lane_0, resol_normal_seqs)
`MIPI_TEST(lane_1_test,        ahb_seqs_lane_1, resol_normal_seqs)
`MIPI_TEST(lane_2_test,        ahb_seqs_lane_2, resol_normal_seqs)
`MIPI_TEST(lane_3_test,        ahb_seqs_lane_3, resol_normal_seqs)

// frames and sync widths
`MIPI_TEST(dsi_frame5_test,    ahb_dsireg_seqs, frame_5_seqs)
`MIPI_TEST(frame_10_test,      ahb_seqs_lane_3, frame_10_seqs)
`MIPI_TEST(vsync_random_test,  ahb_seqs_lane_3, vsync_random_seqs)
`MIPI_TEST(vsync_5_test,       ahb_seqs_lane_3, vsync_5_seqs)
`MIPI_TEST(vsync_10_test,      ahb_seqs_lane_3, vsync_10_seqs)

// pixel patterns
`MIPI_TEST(pixel_random_test,  ahb_seqs_lane_3, pixel_random_seqs)
`MIPI_TEST(pixel_white_test,   ahb_seqs_lane_3, pixel_white_seqs)
`MIPI_TEST(pixel_black_test,   ahb_seqs_lane_3, pixel_black_seqs)
`MIPI_TEST(pixel_red_test,     ahb_seqs_lane_3, pixel_red_seqs)
`MIPI_TEST(pixel_green_test,   ahb_seqs_lane_3, pixel_green_seqs)
`MIPI_TEST(pixel_blue_test,    ahb_seqs_lane_3, pixel_blue_seqs)
`MIPI_TEST(pixel_low_test,     ahb_seqs_lane_3, pixel_low_seqs)
`MIPI_TEST(pixel_high_test,    ahb_seqs_lane_3, pixel_high_seqs)
`MIPI_TEST(pixel_marker_test,  ahb_seqs_lane_3, pixel_marker_seqs)

// resolutions
`MIPI_TEST(resol_normal_test,  ahb_seqs_lane_3, resol_normal_seqs)
`MIPI_RES_TEST(resol_vga_test,    resol_vga_seqs,    640)
`MIPI_RES_TEST(resol_hd_test,     resol_hd_seqs,     1280)
`MIPI_RES_TEST(resol_fullhd_test, resol_fullhd_seqs, 1920)

// registers
`MIPI_REG_TEST(ahb_payloadreg_test, ahb_payloadreg_seqs)
`MIPI_REG_TEST(ahb_dsicmdreg_test,  ahb_dsicmdreg_seqs)
`MIPI_REG_TEST(ahb_dsilngreg_test,  ahb_dsilngreg_seqs)
`MIPI_REG_TEST(ahb_ctrl0reg_test,   ahb_dsictrl0reg_seqs)
`MIPI_REG_TEST(ahb_allreg_test,     ahb_allreg_seqs)

//===============================================================================
// resol_random_test: the resolution is picked at random (weighted towards the
// smaller frames), then the matching word count is programmed and that frame sent
//===============================================================================
class resol_random_test extends mipi_test;

`uvm_component_utils(resol_random_test)

dc_xtn::format r;

function new(string name="resol_random_test",uvm_component parent);
super.new(name,parent);
endfunction

virtual function void make_seqs();
ahb_seqs_lane_3 a;
resol_rand_seqs d;
int pixels;
if(!std::randomize(r) with {r dist {dc_xtn::NORMAL:=4, dc_xtn::VGA:=3, dc_xtn::HD:=2, dc_xtn::FULL_HD:=1};})
  `uvm_fatal("RESOL_RANDOM","resolution randomization failed")
case(r)
  dc_xtn::VGA     : pixels = 640;
  dc_xtn::HD      : pixels = 1280;
  dc_xtn::FULL_HD : pixels = 1920;
  default         : pixels = 10;
endcase
`uvm_info("RESOL_RANDOM",$sformatf("picked %s: %0d pixels per line",r.name(),pixels),UVM_LOW)
a = ahb_seqs_lane_3::type_id::create("ahb_sqsh");
a.set_pixels_per_line(pixels);
d = resol_rand_seqs::type_id::create("dc_sqsh");
d.resol_sel = r;
ahb_sqsh = a;
dc_sqsh  = d;
endfunction

endclass

//===============================================================================
// stream_pick: one randomized stream configuration
//   lanes   : 1..4 active lanes
//   pixels  : line length; SMALL = 1..9, LONG = 11..64 (10 is covered by the lane tests)
//   last    : lanes used on the last beat of a transmission. A transmission is
//             42 + 3 x pixels bytes, so the constraint below picks a line length that
//             ends on exactly `last` lanes: this is how every last-beat case is reached
//             without hand-picked lengths.
//===============================================================================
class stream_pick extends uvm_object;
`uvm_object_utils(stream_pick)

rand int  lanes;
rand int  pixels;
rand int  last;
rand bit  short_line;

constraint c_lanes  {lanes inside {[1:4]};}
constraint c_pixels {short_line -> pixels inside {[1:9]};
                     !short_line -> pixels inside {[11:64]};}
constraint c_last   {last inside {[1:4]}; last <= lanes;
                     ((42 + 3*pixels) % lanes) == ((last == lanes) ? 0 : last);}
constraint c_order  {solve lanes, last, short_line before pixels;}

function new(string name="stream_pick");
super.new(name);
endfunction

function string convert2string();
return $sformatf("%0d lanes, %0d-pixel lines (%0d bytes, last beat on %0d lanes)",lanes,pixels,42+3*pixels,last);
endfunction
endclass

//===============================================================================
// laneN_sweep_test (N = 1, 2, 3, 4): one test per lane count. For every reachable
// last-beat lane count and both line-length classes, a random line length is solved
// by stream_pick, programmed over AHB, and sent as 1-3 lines.
// With 3 lanes the transmission (42 + 3 x pixels bytes) is always a multiple of 3,
// so only "last beat on 3 lanes" exists there.
//===============================================================================
class lane_sweep_base extends mipi_test;

`uvm_component_utils(lane_sweep_base)

int n_lanes = 4;   // set by each laneN_sweep_test

function new(string name="lane_sweep_base",uvm_component parent);
super.new(name,parent);
endfunction

task run_stream(stream_pick s, int lines);
ahb_cfg_seqs  a = ahb_cfg_seqs::type_id::create("ahb_cfg");
line_len_seqs d = line_len_seqs::type_id::create("line_len");
a.pixels = s.pixels;
a.lanes  = s.lanes;
d.pixels = s.pixels;
d.lines  = lines;
`uvm_info("LANE_SWEEP",s.convert2string(),UVM_LOW)
a.start(e_h.ahb_sqr);
d.start(e_h.dc_agth.dc_sqrh);
e_h.sb_h.wait_drain();
endtask

virtual task body();
stream_pick s = stream_pick::type_id::create("s");
int l = n_lanes;
for(int k=1; k<=l; k++)
    for(int sm=0; sm<=1; sm++)
    begin
      if(l == 3 && k != 3)
        continue;   // 42 + 3 x pixels is a multiple of 3: no partial last beat on 3 lanes
      if(!s.randomize() with {lanes == l; last == k; short_line == sm;})
        `uvm_fatal("LANE_SWEEP",$sformatf("no line length for %0d lanes ending on %0d lanes",l,k))
      run_stream(s, $urandom_range(1,3));
    end
endtask

endclass

`define LANE_SWEEP_TEST(TNAME, N) \
class TNAME extends lane_sweep_base; \
`uvm_component_utils(TNAME) \
function new(string name=`"TNAME`",uvm_component parent); \
super.new(name,parent); \
n_lanes = N; \
endfunction \
endclass

`LANE_SWEEP_TEST(lane1_sweep_test, 1)
`LANE_SWEEP_TEST(lane2_sweep_test, 2)
`LANE_SWEEP_TEST(lane3_sweep_test, 3)
`LANE_SWEEP_TEST(lane4_sweep_test, 4)

//===============================================================================
// sync_sweep_test: one frame per VSYNC/HSYNC width class (1, 2..5, 6..9, 10);
// the exact width inside each class is random
//===============================================================================
class sync_sweep_seqs extends dc_seqs;
`uvm_object_utils(sync_sweep_seqs)
int lo[4] = '{1, 2, 6, 10};
int hi[4] = '{1, 5, 9, 10};
function new(string name="sync_sweep_seqs");
super.new(name);
endfunction
task body();
for(int i=0; i<4; i++)
begin
  int j = 3 - i;   // pair a VSYNC class with a different HSYNC class
  req = dc_xtn::type_id::create("req");
  start_item(req);
  if(!req.randomize() with {req.resol == NORMAL; req.no_of_frames == 1;
                            req.v_sync_cycles inside {[local::lo[i]:local::hi[i]]};
                            req.h_sync_cycles inside {[local::lo[j]:local::hi[j]]};})
    `uvm_fatal("SYNC_SWEEP","randomization failed")
  `uvm_info("SYNC_SWEEP",$sformatf("VSYNC %0d cycles, HSYNC %0d cycles",req.v_sync_cycles,req.h_sync_cycles),UVM_LOW)
  finish_item(req);
end
endtask
endclass

`MIPI_TEST(sync_sweep_test, ahb_seqs_lane_1, sync_sweep_seqs)

//===============================================================================
// random_stream_test: several fully random streams (seed decides everything):
// lane count, line length, lines, frames, sync widths, pixel values
//===============================================================================
class random_stream_test extends mipi_test;

`uvm_component_utils(random_stream_test)

function new(string name="random_stream_test",uvm_component parent);
super.new(name,parent);
endfunction

virtual task body();
stream_pick s = stream_pick::type_id::create("s");
repeat(4)
begin
  ahb_cfg_seqs       a = ahb_cfg_seqs::type_id::create("ahb_cfg");
  random_stream_seqs d = random_stream_seqs::type_id::create("rand_stream");
  if(!s.randomize()) `uvm_fatal("RANDOM_STREAM","stream_pick randomization failed")
  `uvm_info("RANDOM_STREAM",s.convert2string(),UVM_LOW)
  a.pixels = s.pixels;
  a.lanes  = s.lanes;
  d.pixels = s.pixels;
  a.start(e_h.ahb_sqr);
  d.start(e_h.dc_agth.dc_sqrh);
  e_h.sb_h.wait_drain();
end
endtask

endclass
