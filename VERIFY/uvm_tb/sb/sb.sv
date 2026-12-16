// sb: end-to-end checker for the DSI transmitter.
//
// Expected side (dc_fifo): one dc_xtn per video line from dc_monitor.
// Actual side  (ppi_fifo): one ppi_xtn per dsi_clk beat from ppi_monitor.
//
// Every video line must leave the DUT as one transmission on the lanes:
//     3 short packets, 1 long packet, 1 short packet
// The byte stream is spread round-robin over the active lanes, so reading the
// enabled lanes 0..3 of each beat rebuilds it in transmit order.
//
// Checks
//   lanes   : enables contiguous from lane 0, never more lanes than dsi_ctrl0 says,
//             only the last beat of a transmission may use fewer lanes, no X data
//   short   : CC FF DI FE CA ECC FF DD, DI = dsi_cmd[8:1], ECC = header ECC of the line
//   long    : AA FF, DI = dsi_cmd[8:1], WC = dsi_lng[16:1] = 3 x pixels of the DC line,
//             ECC recomputed over {WC,DI} (DSI 9.3), payload pixels = DC pixels,
//             CRC-16 recomputed over the payload (DSI 9.6), trailer FF BB
//   stream  : exactly 3 + 1 + 1 packets and 42 + WC bytes per transmission,
//             no byte outside a packet, nothing left over at the end of the test

//==================== SCOREBOARD LOG DETAIL ====================
// Uncomment ONE line. Both commented = original behaviour.
// `define SB_LOG_FULL   // every pixel, ECC and CRC compare (huge logs for VGA/HD/Full HD)
// `define SB_LOG_MIN    // every line verdict + every mismatch + matched pixels of the first N lines (+SB_PIX_LINES=<n>, default 2)
//===============================================================
`ifdef SB_LOG_FULL
  `define SB_LOG_ECC
`elsif SB_LOG_MIN
  `define SB_LOG_ECC
`endif

class sb extends uvm_scoreboard;
`uvm_component_utils(sb)

uvm_tlm_analysis_fifo #(dc_xtn)  dc_fifo;
uvm_tlm_analysis_fifo #(ppi_xtn) ppi_fifo;

dsi_cfg cfg;     // what the AHB set-up programmed

dc_xtn  d_xh;
ppi_xtn p_xh;

// expected video lines, oldest first
dc_xtn exp_line_q[$];

// byte parser
typedef enum {IDLE, SHORT_PKT, LONG_HDR, LONG_PAYLOAD, LONG_TRAILER} pstate_e;
pstate_e   st = IDLE;
bit [7:0]  pkt_q[$];       // bytes of the packet (or trailer) being parsed
bit [7:0]  payload_q[$];   // payload of the long packet being parsed
bit [7:0]  rx_di;
bit [15:0] rx_wc;
bit [7:0]  rx_ecc;

// transmission / lanes
bit in_tx;
bit partial_beat;          // the previous beat used fewer lanes than configured
int tx_short_pre, tx_short_post, tx_long, tx_bytes, tx_lanes, tx_last_lanes;

// counters
int unsigned dc_lines, transmissions, long_pkts, short_pkts;
int unsigned ecc_checks, crc_checks, match_cnt, mismatch_cnt;
int unsigned ppi_beats;
`ifdef SB_LOG_MIN
int sb_pix_lines = 2;      // matched pixels are printed for the first N lines (+SB_PIX_LINES=<n>)
`endif
int line_cnt;              // lines compared so far

//------------------------------------------------------------------ COVERAGE
// lanes used in a beat against lanes configured
covergroup lane_cg with function sample(bit [3:0] en, int nl);
  type_option.merge_instances = 1;
  CP_EN : coverpoint en {bins L1={4'b0001}; bins L2={4'b0011}; bins L3={4'b0111}; bins L4={4'b1111};}
  CP_NL : coverpoint nl {bins N1={1}; bins N2={2}; bins N3={3}; bins N4={4};}
  CX_EN_NL : cross CP_EN, CP_NL {
    ignore_bins more_than_cfg = (binsof(CP_NL.N1) && binsof(CP_EN) intersect {4'b0011,4'b0111,4'b1111}) ||
                                (binsof(CP_NL.N2) && binsof(CP_EN) intersect {4'b0111,4'b1111}) ||
                                (binsof(CP_NL.N3) && binsof(CP_EN) intersect {4'b1111});
    // 42 + 3 x pixels bytes per transmission is always a multiple of 3, so with
    // 3 lanes the last beat is always full: 1 or 2 lanes cannot happen
    ignore_bins three_lane_partial = binsof(CP_NL.N3) && binsof(CP_EN) intersect {4'b0001,4'b0011};
  }
endgroup

// one sample per transmission: line length x lanes, lanes left on the last beat
covergroup tx_cg with function sample(int pixels, int nl, int last_lanes);
  type_option.merge_instances = 1;
  CP_PIX  : coverpoint pixels {bins SMALL={[1:9]}; bins NORMAL={10}; bins CUSTOM={[11:64]};
                               bins VGA={640}; bins HD={1280}; bins FULL_HD={1920};}
  CP_NL   : coverpoint nl {bins N1={1}; bins N2={2}; bins N3={3}; bins N4={4};}
  CP_LAST : coverpoint last_lanes {bins K1={1}; bins K2={2}; bins K3={3}; bins K4={4};}
  CX_PIX_NL : cross CP_PIX, CP_NL {
    // the big frames run only on 4 lanes to keep the regression time reasonable
    ignore_bins big_on_few_lanes = binsof(CP_PIX) intersect {640,1280,1920} && binsof(CP_NL) intersect {[1:3]};
  }
  CX_LAST_NL : cross CP_LAST, CP_NL {
    ignore_bins impossible = (binsof(CP_NL.N1) && binsof(CP_LAST) intersect {[2:4]}) ||
                             (binsof(CP_NL.N2) && binsof(CP_LAST) intersect {[3:4]}) ||
                             (binsof(CP_NL.N3) && binsof(CP_LAST) intersect {1,2,4});
  }
endgroup

// one sample per long packet: framing bytes appearing inside data
covergroup pkt_cg with function sample(bit marker_in_payload, bit aa_in_crc);
  type_option.merge_instances = 1;
  CP_MARKER : coverpoint marker_in_payload {bins NO={0}; bins YES={1};}
  CP_CRC_AA : coverpoint aa_in_crc         {bins YES={1};}
endgroup

// one sample per video line: sync widths and frame position
covergroup line_cg with function sample(int vs, int hs, int frame);
  type_option.merge_instances = 1;
  CP_VS    : coverpoint vs    {bins MIN={1}; bins LOW={[2:5]}; bins HIGH={[6:9]}; bins MAX={10};}
  CP_HS    : coverpoint hs    {bins MIN={1}; bins LOW={[2:5]}; bins HIGH={[6:9]}; bins MAX={10};}
  CP_FRAME : coverpoint frame {bins FIRST={0}; bins SECOND={1}; bins LATER={[2:$]};}
endgroup

// one sample per pixel: extremes of each colour channel
covergroup pix_cg with function sample(bit [23:0] p);
  type_option.merge_instances = 1;
  CP_R : coverpoint p[23:16] {bins ZERO={0}; bins MID={[1:254]}; bins MAX={255};}
  CP_G : coverpoint p[15:8]  {bins ZERO={0}; bins MID={[1:254]}; bins MAX={255};}
  CP_B : coverpoint p[7:0]   {bins ZERO={0}; bins MID={[1:254]}; bins MAX={255};}
endgroup

function new(string name="sb",uvm_component parent);
    super.new(name,parent);
    lane_cg = new();
    tx_cg   = new();
    pkt_cg  = new();
    line_cg = new();
    pix_cg  = new();
endfunction

function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    dc_fifo  = new("dc_fifo",this);
    ppi_fifo = new("ppi_fifo",this);
    if(!uvm_config_db#(dsi_cfg)::get(this,"","dsi_cfg",cfg))
      `uvm_fatal("SB","DSI_CFG GETTING FAILED")
endfunction

//------------------------------------------------------------------ REFERENCE MODEL
// ECC and CRC come from dsi_ref (shared with the sequences)
function bit [7:0] dsi_ecc(bit [23:0] d);
    return dsi_ref::ecc(d);
endfunction

function bit [15:0] dsi_crc(bit [7:0] q[$]);
    return dsi_ref::crc(q);
endfunction

function bit [7:0] exp_ecc();
    return dsi_ecc({cfg.wc(), cfg.di()});
endfunction

//------------------------------------------------------------------ RUN
task run_phase(uvm_phase phase);
fork
begin
    forever
    begin
        dc_fifo.get(d_xh);
        dc_lines++;
        exp_line_q.push_back(d_xh);
        line_cg.sample(d_xh.vs_width, d_xh.hs_width, d_xh.frame_no);
        foreach(d_xh.pixel_data[i]) pix_cg.sample(d_xh.pixel_data[i]);
        `uvm_info("SB_DC",$sformatf("expected line: frame %0d line %0d, %0d pixels",
                  d_xh.frame_no,d_xh.line_no,d_xh.pixel_data.size()),UVM_HIGH)
    end
end
begin
    forever
    begin
        ppi_fifo.get(p_xh);
        check_beat(p_xh);
    end
end
join
endtask

//------------------------------------------------------------------ LANES
function void check_beat(ppi_xtn p);
    bit   [3:0] en;
    logic [7:0] d[4];   // 4-state so X/Z on a lane is still visible
    int k, nl;
    en = {p.ppi_lane3_en===1'b1, p.ppi_lane2_en===1'b1, p.ppi_lane1_en===1'b1, p.ppi_lane0_en===1'b1};
    d  = '{p.ppi_data_lane0, p.ppi_data_lane1, p.ppi_data_lane2, p.ppi_data_lane3};
    if(en == 4'b0000)
    begin
        if(in_tx) end_tx();
        return;
    end
    ppi_beats++;
    nl = cfg.lanes();
    k  = $countones(en);
    if(!in_tx) start_tx(nl);
    if(!(en inside {4'b0001, 4'b0011, 4'b0111, 4'b1111}))
        `uvm_error("SB_LANE",$sformatf("lane enables %04b are not contiguous from lane 0",en))
    if(k > nl)
        `uvm_error("SB_LANE",$sformatf("%0d lanes active, dsi_ctrl0 configures %0d",k,nl))
    if(partial_beat)
        `uvm_error("SB_LANE",$sformatf("beat with lanes %04b after a beat that used fewer than %0d lanes",en,nl))
    partial_beat  = (k < nl);
    tx_last_lanes = k;
    lane_cg.sample(en, nl);
    for(int i=0; i<4; i++)
        if(en[i])
        begin
            if($isunknown(d[i]))
                `uvm_error("SB_LANE",$sformatf("lane %0d enabled with X/Z data",i))
            tx_bytes++;
            process_byte(d[i]);
        end
endfunction

function void start_tx(int nl);
    in_tx         = 1;
    partial_beat  = 0;
    tx_short_pre  = 0;
    tx_short_post = 0;
    tx_long       = 0;
    tx_bytes      = 0;
    tx_lanes      = nl;
endfunction

function void end_tx();
    int exp_bytes = 3*8 + (rx_wc+10) + 8;
    in_tx = 0;
    transmissions++;
    if(st != IDLE)
        `uvm_error("SB_STREAM",$sformatf("transmission %0d ended inside a packet (state %s)",transmissions,st.name()))
    if(tx_short_pre != 3 || tx_long != 1 || tx_short_post != 1)
        `uvm_error("SB_STREAM",$sformatf("transmission %0d: %0d short + %0d long + %0d short packets, expected 3 + 1 + 1",
                   transmissions,tx_short_pre,tx_long,tx_short_post))
    if(tx_bytes != exp_bytes)
        `uvm_error("SB_STREAM",$sformatf("transmission %0d: %0d bytes, expected %0d (42 + WC %0d)",
                   transmissions,tx_bytes,exp_bytes,rx_wc))
    tx_cg.sample(rx_wc/3, tx_lanes, tx_last_lanes);
endfunction

//------------------------------------------------------------------ PACKETS
function void process_byte(bit [7:0] b);
    case(st)
    IDLE:
    begin
        pkt_q.delete();
        pkt_q.push_back(b);
        if(b == 8'hCC)      st = SHORT_PKT;
        else if(b == 8'hAA) st = LONG_HDR;
        else `uvm_error("SB_PACKET",$sformatf("byte %02h outside a packet (expected CC or AA)",b))
    end
    SHORT_PKT:
    begin
        pkt_q.push_back(b);
        if(pkt_q.size() == 8)
        begin
            check_short();
            st = IDLE;
        end
    end
    LONG_HDR:
    begin
        pkt_q.push_back(b);
        if(pkt_q.size() == 6)
        begin
            check_header();
            payload_q.delete();
            pkt_q.delete();
            st = (rx_wc == 0) ? LONG_TRAILER : LONG_PAYLOAD;
        end
    end
    LONG_PAYLOAD:
    begin
        payload_q.push_back(b);
        if(payload_q.size() == rx_wc)
            st = LONG_TRAILER;
    end
    LONG_TRAILER:
    begin
        pkt_q.push_back(b);
        if(pkt_q.size() == 4)
        begin
            check_trailer();
            compare_line();
            st = IDLE;
        end
    end
    endcase
endfunction

// short packet on the wire: CC FF DI FE CA ECC FF DD (data bytes CA FE are fixed in this RTL)
function void check_short();
    bit [7:0] exp[8];
    exp = '{8'hCC, 8'hFF, cfg.di(), 8'hFE, 8'hCA, exp_ecc(), 8'hFF, 8'hDD};
    foreach(exp[i])
        if(pkt_q[i] !== exp[i])
            `uvm_error("SB_SHORT",$sformatf("short packet byte %0d = %02h, expected %02h (packet %p)",i,pkt_q[i],exp[i],pkt_q))
    short_pkts++;
    if(tx_long == 0) tx_short_pre++;
    else             tx_short_post++;
endfunction

// long packet header on the wire: AA FF DI WC_lo WC_hi ECC
function void check_header();
    if(pkt_q[1] !== 8'hFF)
        `uvm_error("SB_PACKET",$sformatf("expected FF after AA, got %02h",pkt_q[1]))
    rx_di  = pkt_q[2];
    rx_wc  = {pkt_q[4], pkt_q[3]};
    rx_ecc = pkt_q[5];
    if(rx_di !== cfg.di())
        `uvm_error("SB_HEADER",$sformatf("DI = %02h, dsi_cmd programs %02h",rx_di,cfg.di()))
    if(rx_wc !== cfg.wc())
        `uvm_error("SB_HEADER",$sformatf("WC = %0d, dsi_lng programs %0d",rx_wc,cfg.wc()))
    if(rx_ecc !== dsi_ecc({rx_wc, rx_di}))
        `uvm_error("SB_ECC",$sformatf("header ECC = %02h, expected %02h for DI %02h WC %0d",
                   rx_ecc,dsi_ecc({rx_wc,rx_di}),rx_di,rx_wc))
    ecc_checks++;
`ifdef SB_LOG_ECC
    `uvm_info("SB_ECC",$sformatf("line %0d: header ECC expected %02h, actual %02h -> %s",
              line_cnt,dsi_ecc({rx_wc,rx_di}),rx_ecc,
              (rx_ecc === dsi_ecc({rx_wc,rx_di})) ? "MATCH" : "MISMATCH"),UVM_NONE)
`endif
    long_pkts++;
    tx_long++;
    `uvm_info("SB_HEADER",$sformatf("long packet: DI %02h WC %0d ECC %02h",rx_di,rx_wc,rx_ecc),UVM_HIGH)
endfunction

// long packet trailer on the wire: CRC_lo CRC_hi FF BB
function void check_trailer();
    bit [15:0] rx_crc  = {pkt_q[1], pkt_q[0]};
    bit [15:0] exp_crc = dsi_crc(payload_q);
    bit marker = 0;
    if(rx_crc !== exp_crc)
        `uvm_error("SB_CRC",$sformatf("payload CRC = %04h, expected %04h (%0d payload bytes)",rx_crc,exp_crc,payload_q.size()))
    crc_checks++;
`ifdef SB_LOG_ECC
    `uvm_info("SB_CRC",$sformatf("line %0d: payload CRC expected %04h, actual %04h -> %s",
              line_cnt,exp_crc,rx_crc,(rx_crc === exp_crc) ? "MATCH" : "MISMATCH"),UVM_NONE)
`endif
    if(pkt_q[2] !== 8'hFF)
        `uvm_error("SB_PACKET",$sformatf("expected FF after CRC, got %02h",pkt_q[2]))
    if(pkt_q[3] !== 8'hBB)
        `uvm_error("SB_PACKET",$sformatf("expected BB at end of long packet, got %02h",pkt_q[3]))
    foreach(payload_q[i]) if(payload_q[i] inside {8'hAA, 8'hCC, 8'hBB, 8'hDD}) marker = 1;
    pkt_cg.sample(marker, pkt_q[0] == 8'hAA || pkt_q[1] == 8'hAA);
endfunction

// payload against the next expected DC line, pixel by pixel, wire order R G B
function void compare_line();
    dc_xtn e;
    int npix, n, bad;
`ifdef SB_LOG_MIN
    if(line_cnt == 0) void'($value$plusargs("SB_PIX_LINES=%d", sb_pix_lines));
`endif
    if(exp_line_q.size() == 0)
    begin
        `uvm_error("SB_COMPARE",$sformatf("long packet with %0d payload bytes but no DC line left to compare",payload_q.size()))
        return;
    end
    e    = exp_line_q.pop_front();
    npix = e.pixel_data.size();
    if(rx_wc != npix*3)
        `uvm_error("SB_WC",$sformatf("frame %0d line %0d: WC %0d bytes, but the DC line had %0d pixels (%0d bytes)",
                   e.frame_no,e.line_no,rx_wc,npix,npix*3))
    n = (payload_q.size()/3 < npix) ? payload_q.size()/3 : npix;
    for(int i=0; i<n; i++)
    begin
        bit [23:0] act = {payload_q[3*i], payload_q[3*i+1], payload_q[3*i+2]};
`ifdef SB_LOG_FULL
        // every pixel, matched or not
        `uvm_info("SB_PIX",$sformatf("frame %0d line %0d pixel %0d: expected %06h, actual %06h -> %s",
                  e.frame_no,e.line_no,i,e.pixel_data[i],act,
                  (act == e.pixel_data[i]) ? "MATCH" : "MISMATCH"),UVM_NONE)
`elsif SB_LOG_MIN
        // every mismatch; matched pixels only for the first sb_pix_lines lines
        if(act != e.pixel_data[i])
            `uvm_info("SB_PIX",$sformatf("frame %0d line %0d pixel %0d: expected %06h, actual %06h -> MISMATCH",
                      e.frame_no,e.line_no,i,e.pixel_data[i],act),UVM_NONE)
        else if(line_cnt < sb_pix_lines)
            `uvm_info("SB_PIX",$sformatf("frame %0d line %0d pixel %0d: expected %06h, actual %06h -> MATCH",
                      e.frame_no,e.line_no,i,e.pixel_data[i],act),UVM_NONE)
`endif
        if(act == e.pixel_data[i]) match_cnt++;
        else
        begin
            mismatch_cnt++;
            if(bad++ < 10)
                `uvm_error("SB_COMPARE",$sformatf("frame %0d line %0d pixel %0d: expected %06h, got %06h",
                           e.frame_no,e.line_no,i,e.pixel_data[i],act))
        end
    end
    if(npix > n)
    begin
        mismatch_cnt += npix - n;
        `uvm_error("SB_COMPARE",$sformatf("frame %0d line %0d: %0d pixels missing from the payload",e.frame_no,e.line_no,npix-n))
    end
    if(bad == 0 && npix == n)
        `uvm_info("SB_MATCH",$sformatf("frame %0d line %0d: %0d pixels match, ECC and CRC ok",e.frame_no,e.line_no,n),UVM_MEDIUM)
`ifdef SB_LOG_ECC
    // one verdict per line, pass or fail
    `uvm_info("SB_LINE",$sformatf("frame %0d line %0d: %0d matched, %0d mismatched, %0d missing -> %s",
              e.frame_no,e.line_no,n-bad,bad,npix-n,(bad==0 && npix==n) ? "PASS" : "FAIL"),UVM_NONE)
`endif
    line_cnt++;
endfunction

//------------------------------------------------------------------ END OF TEST
// called by the tests after the stimulus: returns when every DC line has been
// compared and the lanes are idle, or reports SB_DRAIN after the timeout
task wait_drain(time timeout = 2ms);
    time t0 = $time;
    while((exp_line_q.size() != 0 || in_tx || st != IDLE) && ($time - t0) < timeout)
        #100ns;
    if(exp_line_q.size() != 0 || in_tx || st != IDLE)
        `uvm_error("SB_DRAIN",$sformatf("not drained after %0t: %0d DC lines waiting, lanes %s, parser %s",
                   timeout,exp_line_q.size(),in_tx ? "busy" : "idle",st.name()))
    else
        `uvm_info("SB_DRAIN",$sformatf("all %0d lines compared",dc_lines),UVM_LOW)
endtask

function void check_phase(uvm_phase phase);
    super.check_phase(phase);
    if(exp_line_q.size() != 0)
      `uvm_error("SB_PENDING",$sformatf("%0d DC lines never came out on the lanes (first: frame %0d line %0d)",
                 exp_line_q.size(),exp_line_q[0].frame_no,exp_line_q[0].line_no))
    if(in_tx || st != IDLE)
      `uvm_error("SB_PENDING",$sformatf("test ended in the middle of a transmission (parser %s)",st.name()))
    if(long_pkts > 0 && !cfg.programmed)
      `uvm_error("SB_CFG","packets were sent but dsi_setup() never recorded the configuration")
endfunction

function void report_phase(uvm_phase phase);
    super.report_phase(phase);
    $display("\n========================================");
    $display("           SCOREBOARD REPORT              ");
    $display("========================================");
    $display("DC Lines               : %0d", dc_lines);
    $display("PPI Beats              : %0d", ppi_beats);
    $display("Transmissions          : %0d", transmissions);
    $display("Long Packets           : %0d", long_pkts);
    $display("Short Packets          : %0d", short_pkts);
    $display("ECC Checks             : %0d", ecc_checks);
    $display("CRC Checks             : %0d", crc_checks);
    $display("Matched Pixels         : %0d", match_cnt);
    $display("Mismatched Pixels      : %0d", mismatch_cnt);
    $display("Pending DC Lines       : %0d", exp_line_q.size());
    $display("----------------------------------------");
    $display("LANE COVERAGE          : %0.2f%%", lane_cg.get_coverage());
    $display("TRANSMISSION COVERAGE  : %0.2f%%", tx_cg.get_coverage());
    $display("PACKET COVERAGE        : %0.2f%%", pkt_cg.get_coverage());
    $display("LINE COVERAGE          : %0.2f%%", line_cg.get_coverage());
    $display("PIXEL COVERAGE         : %0.2f%%", pix_cg.get_coverage());
    $display("========================================");
endfunction

endclass
