// -----------------------------------------------------------------------------
// LIFT SERVO CONTROLLER  -  MG995 continuous rotation
// -----------------------------------------------------------------------------
module lift_servo_controller (
    input  wire clk,
    input  wire reset,
    input  wire move_up,
    input  wire move_down,
    output reg  servo_lift
);
    parameter PERIOD     = 1_000_000;
    parameter PULSE_UP   =    50_000;
    parameter PULSE_STOP =    75_000;
    parameter PULSE_DOWN =   100_000;

    reg [19:0] pwm_cnt;
    reg        enabled;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            pwm_cnt    <= 20'd0;
            servo_lift <= 1'b0;
            enabled    <= 1'b0;

        end else begin
            if (move_up || move_down)
                enabled <= 1'b1;

            if (!enabled) begin
                servo_lift <= 1'b0;
                pwm_cnt    <= 20'd0;
            end else begin
                pwm_cnt <= (pwm_cnt >= PERIOD - 1) ? 20'd0 : pwm_cnt + 20'd1;
                if      (move_up)   servo_lift <= (pwm_cnt < PULSE_UP)   ? 1'b1 : 1'b0;
                else if (move_down) servo_lift <= (pwm_cnt < PULSE_DOWN) ? 1'b1 : 1'b0;
                else                servo_lift <= (pwm_cnt < PULSE_STOP) ? 1'b1 : 1'b0;
            end
        end
    end
endmodule
