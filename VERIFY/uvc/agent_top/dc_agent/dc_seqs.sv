class dc_seqs extends uvm_sequence#(dc_xtn);

`uvm_object_utils(dc_seqs)

function new(string name="dc_seqs");
super.new(name);
endfunction

task body();
endtask

endclass

//%%%%%%%%%%%%%%%%% FRAME_5_SEQS %%%%%%%%%%%%%%%%%%%
class frame_5_seqs extends dc_seqs;

`uvm_object_utils(frame_5_seqs)

function new(string name="frame_5_seqs");
super.new(name);
endfunction

task body();
req=dc_xtn::type_id::create("req");
start_item(req);
req.randomize() with {req.resol==NORMAL;
		      req.v_sync_cycles==5;
		      req.h_sync_cycles==5;
		      req.no_of_frames==5;};
finish_item(req);
endtask

endclass

//%%%%%%%%%%%%%%%%% FRAME_10_SEQS %%%%%%%%%%%%%%%%%%%
class frame_10_seqs extends dc_seqs;

`uvm_object_utils(frame_10_seqs)

function new(string name="frame_10_seqs");
super.new(name);
endfunction

task body();
req=dc_xtn::type_id::create("req");
start_item(req);
req.randomize() with {req.resol==NORMAL;
		      req.v_sync_cycles==5;
		      req.h_sync_cycles==5;
		      req.no_of_frames==10;};
finish_item(req);
endtask

endclass

//%%%%%%%%%%%%%%%%% VSYNC_RANDOM_SEQS %%%%%%%%%%%%%%%%%%%
class vsync_random_seqs extends dc_seqs;

`uvm_object_utils(vsync_random_seqs)

function new(string name="vsync_random_seqs");
super.new(name);
endfunction

task body();
req=dc_xtn::type_id::create("req");
start_item(req);
req.randomize() with {req.resol==NORMAL;
	              req.no_of_frames==2;};
finish_item(req);
endtask

endclass

//%%%%%%%%%%%%%%%%% VSYNC_5_SEQS %%%%%%%%%%%%%%%%%%%
class vsync_5_seqs extends dc_seqs;

`uvm_object_utils(vsync_5_seqs)

function new(string name="vsync_5_seqs");
super.new(name);
endfunction

task body();
req=dc_xtn::type_id::create("req");
start_item(req);
req.randomize() with {req.resol==NORMAL;
		              req.v_sync_cycles==5;
		              req.h_sync_cycles==5;
			          req.no_of_frames==2;};
finish_item(req);
endtask

endclass

//%%%%%%%%%%%%%%%%% VSYNC_10_SEQS %%%%%%%%%%%%%%%%%%%
class vsync_10_seqs extends dc_seqs;

`uvm_object_utils(vsync_10_seqs)

function new(string name="vsync_10_seqs");
super.new(name);
endfunction

task body();
req=dc_xtn::type_id::create("req");
start_item(req);
req.randomize() with {req.resol==NORMAL;
		              req.v_sync_cycles==10;
		              req.h_sync_cycles==10;
			          req.no_of_frames==2;};
finish_item(req);
endtask

endclass

//%%%%%%%%%%%%%%%%% PIXEL_RANDOM_SEQS %%%%%%%%%%%%%%%%%%%
class pixel_random_seqs extends dc_seqs;

`uvm_object_utils(pixel_random_seqs)

function new(string name="pixel_random_seqs");
super.new(name);
endfunction

task body();
req=dc_xtn::type_id::create("req");
start_item(req);
req.randomize() with {req.resol==NORMAL;
		              req.v_sync_cycles==10;
		              req.h_sync_cycles==10;
			          req.no_of_frames==2;};
finish_item(req);
endtask

endclass

//%%%%%%%%%%%%%%%%% PIXEL_WHITE_SEQS %%%%%%%%%%%%%%%%%%%
class pixel_white_seqs extends dc_seqs;

`uvm_object_utils(pixel_white_seqs)

function new(string name="pixel_white_seqs");
super.new(name);
endfunction

task body();
req=dc_xtn::type_id::create("req");
start_item(req);
req.randomize() with {req.resol==NORMAL;
		              req.v_sync_cycles==10;
		              req.h_sync_cycles==10;
			          req.no_of_frames ==2;
					   foreach (req.pixel_data[i])
                               req.pixel_data[i] == 24'hFFFFFF;
					  };
finish_item(req);
endtask

endclass

//%%%%%%%%%%%%%%%%% PIXEL_BLACK_SEQS %%%%%%%%%%%%%%%%%%%
class pixel_black_seqs extends dc_seqs;

  `uvm_object_utils(pixel_black_seqs)

  function new(string name = "pixel_black_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol          == NORMAL;
                               req.v_sync_cycles  == 10;
                               req.h_sync_cycles  == 10;
                               req.no_of_frames   == 2;
                              foreach (req.pixel_data[i])
                                req.pixel_data[i] == 24'h000000;
                               })
      `uvm_fatal("PIX_BLACK", "BLACK pixel sequence randomization failed")
    finish_item(req);
  endtask

endclass

//%%%%%%%%%%%%%%%%% PIXEL_RED_SEQS %%%%%%%%%%%%%%%%%%%
class pixel_red_seqs extends dc_seqs;

  `uvm_object_utils(pixel_red_seqs)

  function new(string name = "pixel_red_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol          == NORMAL;
                               req.v_sync_cycles  == 10;
                               req.h_sync_cycles  == 10;
                               req.no_of_frames   == 2;
                              foreach (req.pixel_data[i])
                               req.pixel_data[i] == 24'hFF0000;
                              })
      `uvm_fatal("PIX_RED", "Red pixel sequence randomization failed")
    finish_item(req);
  endtask

endclass

//%%%%%%%%%%%%%%%%% PIXEL_GREEN_SEQS %%%%%%%%%%%%%%%%%%%
class pixel_green_seqs extends dc_seqs;

  `uvm_object_utils(pixel_green_seqs)

  function new(string name = "pixel_green_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol          == NORMAL;
                               req.v_sync_cycles  == 10;
                               req.h_sync_cycles  == 10;
                               req.no_of_frames   == 2;
                              foreach (req.pixel_data[i])
                               req.pixel_data[i] == 24'h00FF00;
                              })
      `uvm_fatal("PIX_GREEN", "Green pixel sequence randomization failed")
    finish_item(req);
  endtask

endclass

//%%%%%%%%%%%%%%%%% PIXEL_BLUE_SEQS %%%%%%%%%%%%%%%%%%%
class pixel_blue_seqs extends dc_seqs;

  `uvm_object_utils(pixel_blue_seqs)

  function new(string name = "pixel_blue_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol          == NORMAL;
                               req.v_sync_cycles  == 10;
                               req.h_sync_cycles  == 10;
                               req.no_of_frames   == 2;
                              foreach (req.pixel_data[i])
                               req.pixel_data[i] == 24'h0000FF;
                              })
      `uvm_fatal("PIX_BLUE", "Blue pixel sequence randomization failed")
    finish_item(req);
  endtask

endclass

//%%%%%%%%%%%%%%%%% PIXEL_LOW_SEQS %%%%%%%%%%%%%%%%%%%
class pixel_low_seqs extends dc_seqs;

  `uvm_object_utils(pixel_low_seqs)

  function new(string name = "pixel_low_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol          == NORMAL;
                               req.v_sync_cycles  == 10;
                               req.h_sync_cycles  == 10;
                               req.no_of_frames   == 2;
                              foreach (req.pixel_data[i])
                                req.pixel_data[i] inside {[24'h000000:24'h00000F]};
                              })
      `uvm_fatal("PIX_LOW", "Low pixel sequence randomization failed")
    finish_item(req);
  endtask

endclass

//%%%%%%%%%%%%%%%%% PIXEL_HIGH_SEQS %%%%%%%%%%%%%%%%%%%
class pixel_high_seqs extends dc_seqs;

  `uvm_object_utils(pixel_high_seqs)

  function new(string name = "pixel_high_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol          == NORMAL;
                               req.v_sync_cycles  == 10;
                               req.h_sync_cycles  == 10;
                               req.no_of_frames   == 2;
                             foreach (req.pixel_data[i])
                                req.pixel_data[i] inside {[24'hFFFFF0:24'hFFFFFF]};
    })
      `uvm_fatal("PIX_HIGH", "High pixel sequence randomization failed")
    finish_item(req);
  endtask

endclass

//%%%%%%%%%%%%%%%%% RESOL_NORMAL_SEQS %%%%%%%%%%%%%%%%%%%
class resol_normal_seqs extends dc_seqs;

  `uvm_object_utils(resol_normal_seqs)

  function new(string name = "resol_normal_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol          == NORMAL;
                               req.v_sync_cycles  == 10;
                               req.h_sync_cycles  == 10;
                               req.no_of_frames   == 2;
                              })
      `uvm_fatal("RESOL_NORMAL", "RESOL_NORMAL pixel sequence randomization failed")
    finish_item(req);
  endtask

endclass

//%%%%%%%%%%%%%%%%% RESOL_HD_SEQS %%%%%%%%%%%%%%%%%%%
class resol_hd_seqs extends dc_seqs;

  `uvm_object_utils(resol_hd_seqs)

  function new(string name = "resol_hd_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol          == HD;
                               req.v_sync_cycles  == 10;
                               req.h_sync_cycles  == 10;
                               req.no_of_frames   == 2;
                              })
      `uvm_fatal("RESOL_HD", "RESOL_HD pixel sequence randomization failed")
    finish_item(req);
  endtask

endclass

//%%%%%%%%%%%%%%%%% RESOL_FULL_HD_SEQS %%%%%%%%%%%%%%%%%%%
class resol_fullhd_seqs extends dc_seqs;

  `uvm_object_utils(resol_fullhd_seqs)

  function new(string name = "resol_fullhd_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol          == FULL_HD;
                               req.v_sync_cycles  == 10;
                               req.h_sync_cycles  == 10;
                               req.no_of_frames   == 2;
                              })
      `uvm_fatal("RESOL_FULLHD", "RESOL_FULLHD pixel sequence randomization failed")
    finish_item(req);
  endtask

endclass

//%%%%%%%%%%%%%%%%% RESOL_VGA_SEQS %%%%%%%%%%%%%%%%%%%
class resol_vga_seqs extends dc_seqs;

  `uvm_object_utils(resol_vga_seqs)

  function new(string name = "resol_vga_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol          == VGA;
                               req.v_sync_cycles  == 10;
                               req.h_sync_cycles  == 10;
                               req.no_of_frames   == 2;
                              })
      `uvm_fatal("RESOL_VGA", "RESOL_VGA pixel sequence randomization failed")
    finish_item(req);
  endtask

endclass

//%%%%%%%%%%%%%%%%% RESOL_RAND_SEQS %%%%%%%%%%%%%%%%%%%
class resol_rand_seqs extends dc_seqs;

  `uvm_object_utils(resol_rand_seqs)

  // picked by the test, because the test must program the matching word count first
  dc_xtn::format resol_sel = dc_xtn::VGA;

  function new(string name = "resol_rand_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol          == local::resol_sel;
                               req.v_sync_cycles  == 10;
                               req.h_sync_cycles  == 10;
                               req.no_of_frames   == 2;
                              })
      `uvm_fatal("RESOL_RAND", "RESOL_RAND pixel sequence randomization failed")
    finish_item(req);
  endtask

endclass

//%%%%%%%%%%%%%%%%% LINE_LEN_SEQS %%%%%%%%%%%%%%%%%%%
// one frame of `lines` lines with `pixels` pixels each (CUSTOM resolution)
class line_len_seqs extends dc_seqs;

  `uvm_object_utils(line_len_seqs)

  int pixels = 10;
  int lines  = 2;

  function new(string name = "line_len_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol          == dc_xtn::CUSTOM;
                               req.no_of_pixels   == local::pixels;
                               req.no_of_lines    == local::lines;
                               req.no_of_frames   == 1;
                              })
      `uvm_fatal("LINE_LEN", "LINE_LEN pixel sequence randomization failed")
    finish_item(req);
  endtask

endclass

//%%%%%%%%%%%%%%%%% PIXEL_MARKER_SEQS %%%%%%%%%%%%%%%%%%%
// payload bytes equal to the framing bytes (AA FF, CC, BB, DD): the scoreboard must
// count WC bytes and never take payload data for a packet boundary
class pixel_marker_seqs extends dc_seqs;

  `uvm_object_utils(pixel_marker_seqs)

  function new(string name = "pixel_marker_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol          == NORMAL;
                               req.v_sync_cycles  == 10;
                               req.h_sync_cycles  == 10;
                               req.no_of_frames   == 2;
                               foreach (req.pixel_data[i])
                                 req.pixel_data[i] inside {24'hAAFFAA, 24'hCCFFDD, 24'hFFBBAA,
                                                           24'hAAAAAA, 24'hDDCCBB, 24'hFF00AA};
                              })
      `uvm_fatal("PIXEL_MARKER", "PIXEL_MARKER pixel sequence randomization failed")
    finish_item(req);
    send_crc_aa_frame();
  endtask

  // A CRC byte equal to AA looks like the start of a long packet. The CRC cannot be
  // constrained directly, so re-randomize a frame until one of its lines has a CRC
  // byte of AA (about 1 in 128 lines), using the same reference model as the scoreboard.
  task send_crc_aa_frame();
    bit [7:0]  q[$];
    bit [15:0] c;
    bit        found;
    int        tries;
    req = dc_xtn::type_id::create("req");
    do
    begin
      if (!req.randomize() with {req.resol == NORMAL; req.no_of_frames == 1;})
        `uvm_fatal("PIXEL_MARKER", "CRC frame randomization failed")
      for (int l = 0; l < req.no_of_lines && !found; l++)
      begin
        dsi_ref::pixels_to_bytes(req.pixel_data, l*req.no_of_pixels, req.no_of_pixels, q);
        c     = dsi_ref::crc(q);
        found = (c[7:0] == 8'hAA) || (c[15:8] == 8'hAA);
      end
      tries++;
    end
    while (!found && tries < 5000);
    if (!found)
      `uvm_fatal("PIXEL_MARKER", "no line with an AA CRC byte found in 5000 tries")
    `uvm_info("PIXEL_MARKER", $sformatf("frame with an AA byte in a line CRC found after %0d tries", tries), UVM_LOW)
    start_item(req);
    finish_item(req);
  endtask

endclass

//%%%%%%%%%%%%%%%%% RANDOM_STREAM_SEQS %%%%%%%%%%%%%%%%%%%
// one random stream: line length, lines, frames and sync widths are random, and each
// colour channel is weighted towards its extremes (0x00 and 0xFF are where byte-order
// and CRC bugs show). The line length is set by the test (it programs WC to match).
class random_stream_seqs extends dc_seqs;

  `uvm_object_utils(random_stream_seqs)

  int pixels = 10;

  function new(string name = "random_stream_seqs");
    super.new(name);
  endfunction

  task body();
    req = dc_xtn::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {req.resol        == dc_xtn::CUSTOM;
                               req.no_of_pixels == local::pixels;
                               req.no_of_lines  inside {[1:4]};
                               req.no_of_frames inside {[1:3]};
                               req.v_sync_cycles dist {1:=1, [2:9]:/3, 10:=1};
                               req.h_sync_cycles dist {1:=1, [2:9]:/3, 10:=1};
                               foreach (req.pixel_data[i]) {
                                 req.pixel_data[i][23:16] dist {8'h00:=1, [8'h01:8'hFE]:/2, 8'hFF:=1};
                                 req.pixel_data[i][15:8]  dist {8'h00:=1, [8'h01:8'hFE]:/2, 8'hFF:=1};
                                 req.pixel_data[i][7:0]   dist {8'h00:=1, [8'h01:8'hFE]:/2, 8'hFF:=1};
                               }
                              })
      `uvm_fatal("RANDOM_STREAM", "random stream randomization failed")
    `uvm_info("RANDOM_STREAM", $sformatf("%0d pixels x %0d lines x %0d frames, VSYNC %0d, HSYNC %0d",
              req.no_of_pixels, req.no_of_lines, req.no_of_frames, req.v_sync_cycles, req.h_sync_cycles), UVM_LOW)
    finish_item(req);
  endtask

endclass

