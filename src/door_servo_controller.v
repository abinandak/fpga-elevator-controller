// -----------------------------------------------------------------------------
// DOOR SERVO CONTROLLER  -  SG90  0° ↔ 90°
//
//   Door OPEN  : 0° → 90°  clockwise        (0.5 ms → 1.5 ms pulse)
//   Door CLOSE : 90° → 0°  anti-clockwise   (1.5 ms → 0.5 ms pulse)
//
//   Period      = 20 ms  = 1_000_000 clocks @ 50 MHz
//   PULSE_CLOSE = 25_000  (0.5 ms →  0°)
//   PULSE_OPEN  = 75_000  (1.5 ms → 90°)
//   STEP_INC    = (75000 - 25000) / 50 = 1000 clocks per step
//   Total sweep time = 50 steps × 20 ms = 1 second
// -----------------------------------------------------------------------------
module door_servo_controller (
    input  wire clk,
    input  wire reset,
    input  wire door_open,
    output reg  servo_door
);
    parameter PERIOD      = 1_000_000;
    parameter PULSE_OPEN  =    75_000;   // 1.5 ms → 90°  (open)
    parameter PULSE_CLOSE =    25_000;   // 0.5 ms →  0°  (closed)
    parameter STEPS       =        50;
    parameter STEP_INC    = (PULSE_OPEN - PULSE_CLOSE) / STEPS;  // 1000

    localparam IDLE    = 2'd0;
    localparam OPENING = 2'd1;
    localparam CLOSING = 2'd2;

    reg [19:0] pwm_cnt;
    reg [19:0] pulse_width;
    reg        enabled;
    reg        door_open_prev;
    reg [5:0]  step_cnt;
    reg [1:0]  state;
    reg        period_tick;

    // Update door_open_prev only on period boundaries (edge-detection fix)
    always @(posedge clk or posedge reset) begin
        if (reset)
            door_open_prev <= 1'b0;
        else if (period_tick)
            door_open_prev <= door_open;
    end

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            pwm_cnt     <= 20'd0;
            pulse_width <= PULSE_CLOSE;
            servo_door  <= 1'b0;
            enabled     <= 1'b0;
            step_cnt    <= 6'd0;
            state       <= IDLE;
            period_tick <= 1'b0;

        end else begin
            period_tick <= 1'b0;

            // PWM counter + period tick
            if (pwm_cnt >= PERIOD - 1) begin
                pwm_cnt     <= 20'd0;
                period_tick <= 1'b1;
            end else
                pwm_cnt <= pwm_cnt + 20'd1;

            if (door_open)
                enabled <= 1'b1;

            if (period_tick) begin
                case (state)
                    IDLE: begin
                        // Rising edge on door_open → sweep 0° → 90° (open CW)
                        if (door_open && !door_open_prev) begin
                            state       <= OPENING;
                            step_cnt    <= 6'd0;
                            pulse_width <= PULSE_CLOSE;   // start from 0°
                        end
                        // Falling edge on door_open → sweep 90° → 0° (close CCW)
                        else if (!door_open && door_open_prev) begin
                            state       <= CLOSING;
                            step_cnt    <= 6'd0;
                            pulse_width <= PULSE_OPEN;    // start from 90°
                        end
                    end

                    OPENING: begin
                        if (step_cnt < STEPS) begin
                            pulse_width <= pulse_width + STEP_INC;  // toward 90°
                            step_cnt    <= step_cnt + 6'd1;
                        end else begin
                            pulse_width <= PULSE_OPEN;    // hold at 90°
                            state       <= IDLE;
                        end
                    end

                    CLOSING: begin
                        if (step_cnt < STEPS) begin
                            pulse_width <= pulse_width - STEP_INC;  // toward 0°
                            step_cnt    <= step_cnt + 6'd1;
                        end else begin
                            pulse_width <= PULSE_CLOSE;   // hold at 0°
                            state       <= IDLE;
                        end
                    end

                    default: state <= IDLE;
                endcase
            end

            // PWM output
            servo_door <= (!enabled) ? 1'b0
                        : (pwm_cnt < pulse_width) ? 1'b1 : 1'b0;
        end
    end
endmodule
