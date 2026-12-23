// =============================================================================
// elevator_final.v  -  3-Floor Elevator Controller (VIP Edition)
// Board : Edge Artix-7 xc7a35tft256-1
// Clock : 50 MHz onboard
// Tool : Vivado 2025.2
// Servos : MG995 (lift, continuous) + SG90 (door, 0-90°)
// VIP    : ESP32 WROOM → UART 9600 baud (Blynk IoT gateway)
//
// CHANGES vs previous version:
//   1. door_servo_controller : PULSE_OPEN=75_000 (90°), PULSE_CLOSE=25_000 (0°)
//   2. door_controller       : smoke_at_ground is now TOP priority (bug fix)


// -----------------------------------------------------------------------------
// TOP LEVEL
// -----------------------------------------------------------------------------
module elevator_top (
    input  wire        clk,
    input  wire        reset,
    input  wire        btn_floor0,
    input  wire        btn_floor1,
    input  wire        btn_floor2,
    input  wire        smoke_detect,   // MQ6 digital out - active LOW
    // ----- VIP UART (ESP32 WROOM) -----
    input  wire        uart_rx_pin,    // ESP32 TX2 GPIO17 → FPGA  (T12 in XDC)
    output wire        uart_tx_pin,    // FPGA → ESP32 RX2 GPIO16  (P14 in XDC)
    // ----- Outputs -----
    output wire        servo_lift,
    output wire        servo_door,
    output wire        door_led,
    output wire        smoke_led,
    output wire        led_move_up,
    output wire        led_move_down,
    output wire        buzzer,
    output wire [6:0]  seg,
    output wire [3:0]  an
);

    // -------------------------------------------------------------------------
    // Smoke sensor - 2-stage synchronizer (active LOW → active HIGH)
    // -------------------------------------------------------------------------
    reg smoke_sync1, smoke_sync2;
    always @(posedge clk) begin
        smoke_sync1 <= ~smoke_detect;
        smoke_sync2 <= smoke_sync1;
    end
    wire smoke_alert = smoke_sync2;

    assign smoke_led = smoke_alert;
    assign buzzer    = smoke_alert;


    // -------------------------------------------------------------------------
    // Button debounce
    // -------------------------------------------------------------------------
    wire btn0_clean, btn1_clean, btn2_clean;

    debounce #(.COUNT_MAX(1_000_000)) DB0 (
        .clk(clk), .reset(reset), .button(btn_floor0), .clean(btn0_clean));
    debounce #(.COUNT_MAX(1_000_000)) DB1 (
        .clk(clk), .reset(reset), .button(btn_floor1), .clean(btn1_clean));
    debounce #(.COUNT_MAX(1_000_000)) DB2 (
        .clk(clk), .reset(reset), .button(btn_floor2), .clean(btn2_clean));


    // -------------------------------------------------------------------------
    // UART RX  -  bytes arriving from ESP32
    // -------------------------------------------------------------------------
    wire       rx_valid;
    wire [7:0] rx_data;

    uart_rx u_rx (
        .clk      (clk),
        .reset    (reset),
        .rx       (uart_rx_pin),
        .rx_valid (rx_valid),
        .rx_data  (rx_data)
    );


    // -------------------------------------------------------------------------
    // Shared wires
    // -------------------------------------------------------------------------
    wire [1:0] current_floor;
    wire       moving;
    wire       door_open;


    // -------------------------------------------------------------------------
    // VIP Controller
    // -------------------------------------------------------------------------
    wire       vip_active;
    wire [1:0] vip_floor;

    wire vip_at_floor = vip_active && (current_floor == vip_floor);

    vip_controller u_vip (
        .clk          (clk),
        .reset        (reset),
        .rx_valid     (rx_valid),
        .rx_data      (rx_data),
        .smoke_alert  (smoke_alert),
        .door_open    (door_open),
        .current_floor(current_floor),
        .vip_active   (vip_active),
        .vip_floor    (vip_floor)
    );


    // -------------------------------------------------------------------------
    // Request / Direction / Floor / Door / Servo sub-modules
    // -------------------------------------------------------------------------
    wire req_floor0, req_floor1, req_floor2;
    wire move_up, move_down;
    wire has_target;

    assign led_move_up   = move_up;
    assign led_move_down = move_down;

    request_controller u_req (
        .clk          (clk),
        .reset        (reset),
        .smoke_alert  (smoke_alert),
        .vip_active   (vip_active),
        .vip_floor    (vip_floor),
        .btn_floor0   (btn0_clean),
        .btn_floor1   (btn1_clean),
        .btn_floor2   (btn2_clean),
        .moving       (moving),
        .door_open    (door_open),
        .current_floor(current_floor),
        .req_floor0   (req_floor0),
        .req_floor1   (req_floor1),
        .req_floor2   (req_floor2),
        .has_target   (has_target)
    );

    direction_control u_dir (
        .clk          (clk),
        .reset        (reset),
        .smoke_alert  (smoke_alert),
        .req_floor0   (req_floor0),
        .req_floor1   (req_floor1),
        .req_floor2   (req_floor2),
        .current_floor(current_floor),
        .moving       (moving),
        .door_open    (door_open),
        .move_up      (move_up),
        .move_down    (move_down)
    );

    floor_counter u_floor (
        .clk          (clk),
        .reset        (reset),
        .smoke_alert  (smoke_alert),
        .move_up      (move_up),
        .move_down    (move_down),
        .current_floor(current_floor),
        .moving       (moving)
    );

    door_controller u_door (
        .clk          (clk),
        .reset        (reset),
        .smoke_alert  (smoke_alert),
        .moving       (moving),
        .has_target   (has_target),
        .vip_at_floor (vip_at_floor),
        .current_floor(current_floor),
        .req_floor0   (req_floor0),
        .req_floor1   (req_floor1),
        .req_floor2   (req_floor2),
        .door_open    (door_open),
        .door_led     (door_led)
    );

    lift_servo_controller u_lift_servo (
        .clk       (clk),
        .reset     (reset),
        .move_up   (move_up),
        .move_down (move_down),
        .servo_lift(servo_lift)
    );

    door_servo_controller u_door_servo (
        .clk       (clk),
        .reset     (reset),
        .door_open (door_open),
        .servo_door(servo_door)
    );

    seven_segment u_seg (
        .smoke_alert  (smoke_alert),
        .vip_active   (vip_active),
        .current_floor(current_floor),
        .seg          (seg),
        .an           (an)
    );


    // -------------------------------------------------------------------------
    // UART TX  -  status feedback to ESP32 / Blynk
    // -------------------------------------------------------------------------
    wire       tx_valid;
    wire [7:0] tx_data;
    wire       tx_busy;

    status_reporter u_status (
        .clk          (clk),
        .reset        (reset),
        .current_floor(current_floor),
        .door_open    (door_open),
        .moving       (moving),
        .smoke_alert  (smoke_alert),
        .tx_busy      (tx_busy),
        .tx_valid     (tx_valid),
        .tx_data      (tx_data)
    );

    uart_tx u_tx (
        .clk     (clk),
        .reset   (reset),
        .tx_valid(tx_valid),
        .tx_data (tx_data),
        .tx      (uart_tx_pin),
        .tx_busy (tx_busy)
    );

endmodule
