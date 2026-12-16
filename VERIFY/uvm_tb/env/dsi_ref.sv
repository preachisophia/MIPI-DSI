// dsi_ref: reference model of the DSI header ECC and payload CRC.
// Used by the scoreboard to check the DUT, and by sequences that need to know
// the CRC of a line before sending it (to hit rare CRC values on purpose).
class dsi_ref;

// DSI 9.3 Table 22: P5..P0 over header bits D0..D23 = {WC[15:0], DI[7:0]}, P7/P6 = 0
static function bit [7:0] ecc(bit [23:0] d);
    ecc[0] = d[0]^d[1]^d[2]^d[4]^d[5]^d[7]^d[10]^d[11]^d[13]^d[16]^d[20]^d[21]^d[22]^d[23];
    ecc[1] = d[0]^d[1]^d[3]^d[4]^d[6]^d[8]^d[10]^d[12]^d[14]^d[17]^d[20]^d[21]^d[22]^d[23];
    ecc[2] = d[0]^d[2]^d[3]^d[5]^d[6]^d[9]^d[11]^d[12]^d[15]^d[18]^d[20]^d[21]^d[22];
    ecc[3] = d[1]^d[2]^d[3]^d[7]^d[8]^d[9]^d[13]^d[14]^d[15]^d[19]^d[20]^d[21]^d[23];
    ecc[4] = d[4]^d[5]^d[6]^d[7]^d[8]^d[9]^d[16]^d[17]^d[18]^d[19]^d[20]^d[22]^d[23];
    ecc[5] = d[10]^d[11]^d[12]^d[13]^d[14]^d[15]^d[16]^d[17]^d[18]^d[19]^d[21]^d[22]^d[23];
    ecc[7:6] = 2'b00;
endfunction

// DSI 9.6: CRC-16 x^16+x^12+x^5+1, seed 0xFFFF, bytes in transmit order, LS bit first
static function bit [15:0] crc(bit [7:0] q[$]);
    bit [15:0] c = 16'hFFFF;
    foreach(q[i])
      for(int b=0; b<8; b++)
        c = (c[0] ^ q[i][b]) ? ((c >> 1) ^ 16'h8408) : (c >> 1);
    return c;
endfunction

// payload bytes of a line of pixels: R, G, B per pixel (DSI 8.8.23)
static function void pixels_to_bytes(bit [23:0] px[], int first, int count, ref bit [7:0] q[$]);
    q.delete();
    for(int i=first; i<first+count; i++)
    begin
      q.push_back(px[i][23:16]);
      q.push_back(px[i][15:8]);
      q.push_back(px[i][7:0]);
    end
endfunction

endclass
