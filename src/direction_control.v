// -----------------------------------------------------------------------------
// DIRECTION CONTROL
// -----------------------------------------------------------------------------
module direction_control (
    input  wire        clk,
    input  wire        reset,
    input  wire        smoke_alert,
    input  wire        req_floor0,
    input  wire        req_floor1,
    input  wire        req_floor2,
    input  wire [1:0]  current_floor,
    input  wire        moving,
    input  wire        door_open,
    output reg         move_up,
    output reg         move_down
);
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            move_up   <= 1'b0;
            move_down <= 1'b0;

        end else if (moving || door_open) begin
            // Hold direction while moving or door is open

        end else begin
            move_up   <= 1'b0;
            move_down <= 1'b0;

            if (smoke_alert) begin
                if (current_floor != 2'd0)
                    move_down <= 1'b1;

            end else begin
                case (current_floor)
                    2'd0: begin
                        if      (req_floor1) move_up <= 1'b1;
                        else if (req_floor2) move_up <= 1'b1;
                    end
                    2'd1: begin
                        if      (req_floor0) move_down <= 1'b1;
                        else if (req_floor2) move_up   <= 1'b1;
                    end
                    2'd2: begin
                        if      (req_floor1) move_down <= 1'b1;
                        else if (req_floor0) move_down <= 1'b1;
                    end
                    default: ;
                endcase
            end
        end
    end
endmodule
