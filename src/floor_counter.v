// -----------------------------------------------------------------------------
// FLOOR COUNTER
// -----------------------------------------------------------------------------
module floor_counter (
    input  wire        clk,
    input  wire        reset,
    input  wire        smoke_alert,
    input  wire        move_up,
    input  wire        move_down,
    output reg  [1:0]  current_floor,
    output reg         moving
);
    parameter CLOCK_DIV = 150_000_000;  // 3 s @ 50 MHz

    reg [27:0] counter;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            current_floor <= 2'd0;
            moving        <= 1'b0;
            counter       <= 28'd0;

        end else if (smoke_alert && current_floor != 2'd0) begin
            moving <= 1'b1;
            if (counter >= CLOCK_DIV - 1) begin
                counter       <= 28'd0;
                moving        <= 1'b0;
                current_floor <= current_floor - 2'd1;
            end else
                counter <= counter + 28'd1;

        end else if (smoke_alert && current_floor == 2'd0) begin
            moving  <= 1'b0;
            counter <= 28'd0;

        end else if (move_up || move_down) begin
            moving <= 1'b1;
            if (counter >= CLOCK_DIV - 1) begin
                counter <= 28'd0;
                moving  <= 1'b0;
                if      (move_up   && current_floor < 2'd2) current_floor <= current_floor + 2'd1;
                else if (move_down && current_floor > 2'd0) current_floor <= current_floor - 2'd1;
            end else
                counter <= counter + 28'd1;

        end else begin
            moving  <= 1'b0;
            counter <= 28'd0;
        end
    end
endmodule
