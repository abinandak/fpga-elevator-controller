// -----------------------------------------------------------------------------
// SEVEN SEGMENT  (smoke='F'  vip='P'  normal=0/1/2)
//   seg[6:0] = { g, f, e, d, c, b, a }   0 = segment ON  (common anode)
//
//   '0' = 7'b1000000    '1' = 7'b1111001    '2' = 7'b0100100
//   'P' = 7'b0001100    'F' = 7'b0001110
//   Priority: smoke > vip > floor
// -----------------------------------------------------------------------------
module seven_segment (
    input  wire        smoke_alert,
    input  wire        vip_active,
    input  wire [1:0]  current_floor,
    output reg  [6:0]  seg,
    output wire [3:0]  an
);
    assign an = 4'b1110;  // rightmost digit only

    always @(*) begin
        if (smoke_alert) begin
            seg = 7'b0001110;   // F  (fire / emergency)
        end else if (vip_active) begin
            seg = 7'b0001100;   // P  (priority / VIP)
        end else begin
            case (current_floor)
                2'd0:    seg = 7'b1000000;  // 0
                2'd1:    seg = 7'b1111001;  // 1
                2'd2:    seg = 7'b0100100;  // 2
                default: seg = 7'b1111111;  // blank
            endcase
        end
    end
endmodule
