class dc_xtn extends uvm_sequence_item;

`uvm_object_utils(dc_xtn)

//INPUT
rand bit [23:0] pixel_data[];
bit [23:0] pixel_data_quemon;
logic 	     data_valid;
logic 	     hsync;
logic        vsync;

// CUSTOM: any small line length, used to hit every last-beat lane pattern
typedef enum{HD,VGA,FULL_HD,NORMAL,CUSTOM}format;
rand format resol;

// filled by dc_monitor (one transaction per video line)
int frame_no;    // frame the line belongs to (counted from the first VSYNC)
int line_no;     // line number inside the frame
int vs_width;    // width of the last VSYNC pulse in pclk cycles
int hs_width;    // width of the last HSYNC pulse in pclk cycles

int vbp;
int vfp;
int hbp;
int hfp;
  
int vbs;
int vbe;
int hbs;
int hbe;
  
int vactive;
int hactive;
  
int vtotal;
int htotal;
  
//For eg My pixel is 5x3 with 1 frame (then 5 pixels per line  so 3 hsync lines with 1 frame)
//this is for 10x3 so 10 pixels per line and totaly 3 lines with one frame) 
rand int no_of_pixels;
rand int no_of_lines;
rand int no_of_frames;
rand int v_sync_cycles;
rand int h_sync_cycles;

//CONSTRAINTS
constraint c_resolution
{
  (resol == HD)      -> (no_of_pixels == 1280 && no_of_lines == 720);
  (resol == VGA)     -> (no_of_pixels == 640  && no_of_lines == 480);
  (resol == FULL_HD) -> (no_of_pixels == 1920 && no_of_lines == 1080);
  (resol == NORMAL)  -> (no_of_pixels == 10   && no_of_lines == 3);
  (resol == CUSTOM)  -> (no_of_pixels inside {[1:64]} && no_of_lines inside {[1:8]});
}

// mostly small frames when a sequence does not pick the resolution itself
constraint c_resol_dist {resol dist {NORMAL:=5, CUSTOM:=3, VGA:=1, HD:=1, FULL_HD:=1};}

// the word count (3 bytes per RGB888 pixel) must fit the 16-bit WC field
constraint c_wc_fits {no_of_pixels > 0; no_of_pixels*3 <= 65535;}

// frames per stream; the driver loops no_of_frames times
constraint c_frames {no_of_frames inside {[1:10]};}

// solve the frame shape first so the large pixel array is sized before it is filled
constraint c_order {solve resol before no_of_pixels, no_of_lines;}

constraint c_pixel_data_size{pixel_data.size() == no_of_pixels*no_of_lines;}

// Bound the sync widths: the driver loops repeat(v_sync_cycles/h_sync_cycles),
// and post_randomize computes hbp = hbe - h_sync_cycles with hbe = 10.
constraint c_sync_cycles
{
  v_sync_cycles inside {[1:10]};
  h_sync_cycles inside {[1:10]};
}

function void post_randomize();    
begin
    vbp=5;
    vfp=5;

    hbs    = 20;
    hbe    = 10;
    htotal = 25;
   
end 
    // back porch after HSYNC: the driver only drives HSYNC low inside the back porch,
    // so it must be at least 1 cycle (with h_sync_cycles = 10, hbe - h_sync_cycles = 0
    // left HSYNC high through the whole line; caught by DC_A3)
    hbp = (hbe > h_sync_cycles) ? hbe-h_sync_cycles : 1;
    hfp = htotal-hbs;//5
    hactive = htotal-(hbe+hfp);

endfunction

function new(string name="dc_xtn");
super.new(name);
endfunction

function void do_print(uvm_printer printer);
super.do_print(printer);
printer.print_field("vsync",this.vsync,1,UVM_BIN);
printer.print_field("hsync",this.hsync,1,UVM_BIN);
printer.print_field("data_valid",this.data_valid,1,UVM_BIN);
$display("//////////////// IT PRINTS ENTIRE PIXELS THAT RANDOMIZED //////////////");
foreach(pixel_data[i])
printer.print_field($sformatf("pixel_data[%0d]",i),pixel_data[i],24,UVM_HEX);
endfunction

function void driver_print_line(int lines);
   int start;
   int finish;

   start  = lines * no_of_pixels;
   finish = start + no_of_pixels;

   $display("---------------DC_DRV FOR LINES ALONE----------------------");
   $display("DRIVER_LINE NUMBER = %0d",lines);

    for(int i=start;i<finish;i++)
      $display("pixel_data[%0d] = %h",i,pixel_data[i]);

endfunction

endclass


