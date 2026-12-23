// -----------------------------------------------------------------------------
// VIP CONTROLLER
//   '0'=floor0  '1'=floor1  '2'=floor2  'X'=cancel
//   Auto-cancel when door opens at vip_floor.
//   Safety: smoke_alert immediately cancels VIP.
// -----------------------------------------------------------------------------
module vip_controller (
    input  wire       clk,
    input  wire       reset,
    input  wire       rx_valid,
    input  wire [7:0] rx_data,
    input  wire       smoke_alert,
    input  wire       door_open,
    input  wire [1:0] current_floor,
    output reg        vip_active,
    output reg  [1:0] vip_floor
);
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            vip_active <= 1'b0;
            vip_floor  <= 2'd0;

        end else if (smoke_alert) begin
            vip_active <= 1'b0;

        end else if (rx_valid) begin
            case (rx_data)
                8'h30: begin vip_active <= 1'b1; vip_floor <= 2'd0; end  // '0'
                8'h31: begin vip_active <= 1'b1; vip_floor <= 2'd1; end  // '1'
                8'h32: begin vip_active <= 1'b1; vip_floor <= 2'd2; end  // '2'
                8'h58: begin vip_active <= 1'b0;                    end  // 'X'
                default: ;
            endcase

        end else if (vip_active && door_open && (current_floor == vip_floor)) begin
            vip_active <= 1'b0;
        end
    end
endmodule
