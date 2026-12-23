// -----------------------------------------------------------------------------
// REQUEST CONTROLLER  (VIP override)
//   VIP mode: cancels all normal requests, forces only vip_floor active.
//   Normal mode: rising-edge button detection, clears on door open.
// -----------------------------------------------------------------------------
module request_controller (
    input  wire        clk,
    input  wire        reset,
    input  wire        smoke_alert,
    input  wire        vip_active,
    input  wire [1:0]  vip_floor,
    input  wire        btn_floor0,
    input  wire        btn_floor1,
    input  wire        btn_floor2,
    input  wire        moving,
    input  wire        door_open,
    input  wire [1:0]  current_floor,
    output reg         req_floor0,
    output reg         req_floor1,
    output reg         req_floor2,
    output wire        has_target
);
    reg btn0_prev, btn1_prev, btn2_prev;

    wire rise0 = btn_floor0 & ~btn0_prev;
    wire rise1 = btn_floor1 & ~btn1_prev;
    wire rise2 = btn_floor2 & ~btn2_prev;

    assign has_target = req_floor0 | req_floor1 | req_floor2;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            req_floor0 <= 1'b0;
            req_floor1 <= 1'b0;
            req_floor2 <= 1'b0;
            btn0_prev  <= 1'b0;
            btn1_prev  <= 1'b0;
            btn2_prev  <= 1'b0;

        end else begin
            btn0_prev <= btn_floor0;
            btn1_prev <= btn_floor1;
            btn2_prev <= btn_floor2;

            if (smoke_alert) begin
                req_floor0 <= 1'b0;
                req_floor1 <= 1'b0;
                req_floor2 <= 1'b0;

            end else if (vip_active) begin
                req_floor0 <= ((vip_floor == 2'd0) && (current_floor != 2'd0)) ? 1'b1 : 1'b0;
                req_floor1 <= ((vip_floor == 2'd1) && (current_floor != 2'd1)) ? 1'b1 : 1'b0;
                req_floor2 <= ((vip_floor == 2'd2) && (current_floor != 2'd2)) ? 1'b1 : 1'b0;

                if (door_open) begin
                    case (current_floor)
                        2'd0: req_floor0 <= 1'b0;
                        2'd1: req_floor1 <= 1'b0;
                        2'd2: req_floor2 <= 1'b0;
                        default: ;
                    endcase
                end

            end else begin
                if (rise0 && !(current_floor == 2'd0 && !moving)) req_floor0 <= 1'b1;
                if (rise1 && !(current_floor == 2'd1 && !moving)) req_floor1 <= 1'b1;
                if (rise2 && !(current_floor == 2'd2 && !moving)) req_floor2 <= 1'b1;

                if (door_open) begin
                    case (current_floor)
                        2'd0: req_floor0 <= 1'b0;
                        2'd1: req_floor1 <= 1'b0;
                        2'd2: req_floor2 <= 1'b0;
                        default: ;
                    endcase
                end
            end
        end
    end
endmodule
