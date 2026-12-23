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


// -----------------------------------------------------------------------------
// DEBOUNCE
// -----------------------------------------------------------------------------
module debounce (
    input  wire clk,
    input  wire reset,
    input  wire button,
    output reg  clean
);
    parameter COUNT_MAX = 1_000_000;

    reg [20:0] counter;
    reg        button_sync;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            clean       <= 1'b0;
            counter     <= 21'd0;
            button_sync <= 1'b0;
        end else begin
            button_sync <= button;
            if (button_sync == clean) begin
                counter <= 21'd0;
            end else begin
                counter <= counter + 21'd1;
                if (counter >= COUNT_MAX) begin
                    clean   <= button_sync;
                    counter <= 21'd0;
                end
            end
        end
    end
endmodule


// -----------------------------------------------------------------------------
// UART RX
//   9600 baud, 8N1, 50 MHz clock → 5208 clocks per bit.
//   2-stage synchronizer on RX line before sampling.
// -----------------------------------------------------------------------------
module uart_rx (
    input  wire       clk,
    input  wire       reset,
    input  wire       rx,
    output reg        rx_valid,
    output reg  [7:0] rx_data
);
    parameter CLKS_PER_BIT = 5208;

    localparam S_IDLE  = 2'd0;
    localparam S_START = 2'd1;
    localparam S_DATA  = 2'd2;
    localparam S_STOP  = 2'd3;

    reg [1:0]  state;
    reg [12:0] clk_cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  rx_shift;
    reg        rx_s1, rx_s2;

    always @(posedge clk) begin
        rx_s1 <= rx;
        rx_s2 <= rx_s1;
    end

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            state    <= S_IDLE;
            clk_cnt  <= 0;
            bit_idx  <= 0;
            rx_shift <= 0;
            rx_valid <= 0;
            rx_data  <= 0;
        end else begin
            rx_valid <= 1'b0;

            case (state)
                S_IDLE: begin
                    if (!rx_s2)
                        { state, clk_cnt } <= { S_START, 13'd0 };
                end

                S_START: begin
                    if (clk_cnt == CLKS_PER_BIT / 2) begin
                        clk_cnt <= 0;
                        if (!rx_s2) begin
                            bit_idx <= 0;
                            state   <= S_DATA;
                        end else begin
                            state   <= S_IDLE;
                        end
                    end else
                        clk_cnt <= clk_cnt + 1;
                end

                S_DATA: begin
                    if (clk_cnt == CLKS_PER_BIT - 1) begin
                        clk_cnt           <= 0;
                        rx_shift[bit_idx] <= rx_s2;
                        if (bit_idx == 7)
                            state <= S_STOP;
                        else
                            bit_idx <= bit_idx + 1;
                    end else
                        clk_cnt <= clk_cnt + 1;
                end

                S_STOP: begin
                    if (clk_cnt == CLKS_PER_BIT - 1) begin
                        clk_cnt <= 0;
                        state   <= S_IDLE;
                        if (rx_s2) begin
                            rx_valid <= 1'b1;
                            rx_data  <= rx_shift;
                        end
                    end else
                        clk_cnt <= clk_cnt + 1;
                end
            endcase
        end
    end
endmodule


// -----------------------------------------------------------------------------
// UART TX
//   9600 baud, 8N1.
// -----------------------------------------------------------------------------
module uart_tx (
    input  wire       clk,
    input  wire       reset,
    input  wire       tx_valid,
    input  wire [7:0] tx_data,
    output reg        tx,
    output wire       tx_busy
);
    parameter CLKS_PER_BIT = 5208;

    localparam S_IDLE  = 2'd0;
    localparam S_START = 2'd1;
    localparam S_DATA  = 2'd2;
    localparam S_STOP  = 2'd3;

    reg [1:0]  state;
    reg [12:0] clk_cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  tx_shift;

    assign tx_busy = (state != S_IDLE);

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            state    <= S_IDLE;
            tx       <= 1'b1;
            clk_cnt  <= 0;
            bit_idx  <= 0;
            tx_shift <= 0;
        end else begin
            case (state)
                S_IDLE: begin
                    tx <= 1'b1;
                    if (tx_valid) begin
                        tx_shift <= tx_data;
                        clk_cnt  <= 0;
                        state    <= S_START;
                    end
                end

                S_START: begin
                    tx <= 1'b0;
                    if (clk_cnt == CLKS_PER_BIT - 1) begin
                        clk_cnt <= 0;
                        bit_idx <= 0;
                        state   <= S_DATA;
                    end else
                        clk_cnt <= clk_cnt + 1;
                end

                S_DATA: begin
                    tx <= tx_shift[bit_idx];
                    if (clk_cnt == CLKS_PER_BIT - 1) begin
                        clk_cnt <= 0;
                        if (bit_idx == 7)
                            state <= S_STOP;
                        else
                            bit_idx <= bit_idx + 1;
                    end else
                        clk_cnt <= clk_cnt + 1;
                end

                S_STOP: begin
                    tx <= 1'b1;
                    if (clk_cnt == CLKS_PER_BIT - 1) begin
                        clk_cnt <= 0;
                        state   <= S_IDLE;
                    end else
                        clk_cnt <= clk_cnt + 1;
                end
            endcase
        end
    end
endmodule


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


// -----------------------------------------------------------------------------
// STATUS REPORTER
//   Detects state changes and queues one ASCII byte per change to uart_tx.
//   '0'/'1'/'2' = floor   'D'/'d' = door   'M'/'m' = moving   'S'/'s' = smoke
//   Priority: smoke > moving > door > floor
// -----------------------------------------------------------------------------
module status_reporter (
    input  wire       clk,
    input  wire       reset,
    input  wire [1:0] current_floor,
    input  wire       door_open,
    input  wire       moving,
    input  wire       smoke_alert,
    input  wire       tx_busy,
    output reg        tx_valid,
    output reg  [7:0] tx_data
);
    reg [1:0] prev_floor;
    reg       prev_door, prev_moving, prev_smoke;
    reg       need_floor, need_door, need_moving, need_smoke;

    wire [7:0] floor_byte  = 8'd48 + {6'd0, current_floor};
    wire [7:0] door_byte   = door_open   ? 8'h44 : 8'h64;
    wire [7:0] moving_byte = moving      ? 8'h4D : 8'h6D;
    wire [7:0] smoke_byte  = smoke_alert ? 8'h53 : 8'h73;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            prev_floor  <= 2'd0;
            prev_door   <= 1'b0;
            prev_moving <= 1'b0;
            prev_smoke  <= 1'b0;
            need_floor  <= 1'b0;
            need_door   <= 1'b0;
            need_moving <= 1'b0;
            need_smoke  <= 1'b0;
            tx_valid    <= 1'b0;
            tx_data     <= 8'd0;
        end else begin
            tx_valid <= 1'b0;

            // Phase 1: detect changes
            if (current_floor != prev_floor) begin
                prev_floor <= current_floor;
                need_floor <= 1'b1;
            end
            if (door_open != prev_door) begin
                prev_door <= door_open;
                need_door <= 1'b1;
            end
            if (moving != prev_moving) begin
                prev_moving <= moving;
                need_moving <= 1'b1;
            end
            if (smoke_alert != prev_smoke) begin
                prev_smoke <= smoke_alert;
                need_smoke <= 1'b1;
            end

            // Phase 2: drain one byte per free TX window
            if (!tx_busy) begin
                if (need_smoke) begin
                    tx_data    <= smoke_byte;
                    tx_valid   <= 1'b1;
                    need_smoke <= 1'b0;
                end else if (need_moving) begin
                    tx_data     <= moving_byte;
                    tx_valid    <= 1'b1;
                    need_moving <= 1'b0;
                end else if (need_door) begin
                    tx_data   <= door_byte;
                    tx_valid  <= 1'b1;
                    need_door <= 1'b0;
                end else if (need_floor) begin
                    tx_data    <= floor_byte;
                    tx_valid   <= 1'b1;
                    need_floor <= 1'b0;
                end
            end
        end
    end
endmodule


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


// -----------------------------------------------------------------------------
// DOOR CONTROLLER  smoke emergency door open
//     P5  arrival            → open on normal floor request served
//     P6  door_open timer    → auto-close after 2 seconds
// -----------------------------------------------------------------------------
module door_controller (
    input  wire        clk,
    input  wire        reset,
    input  wire        smoke_alert,
    input  wire        moving,
    input  wire        has_target,
    input  wire        vip_at_floor,
    input  wire [1:0]  current_floor,
    input  wire        req_floor0,
    input  wire        req_floor1,
    input  wire        req_floor2,
    output reg         door_open,
    output wire        door_led
);
    parameter DOOR_OPEN_TIME = 100_000_000;  // 2 s @ 50 MHz

    reg [26:0] door_timer;
    reg        moving_prev;

    assign door_led = door_open;

    always @(posedge clk or posedge reset) begin
        if (reset) moving_prev <= 1'b0;
        else       moving_prev <= moving;
    end

    // Normal arrival: lift just stopped AND a request is pending
    wire arrival = moving_prev & ~moving & has_target;

    // FIX: top-priority smoke open - uses ~moving directly, NOT moving_prev.
    // Fires the exact clock cycle the elevator stops at floor 0 during fire.
    wire smoke_at_ground = smoke_alert & (current_floor == 2'd0) & ~moving;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            door_open  <= 1'b0;
            door_timer <= 27'd0;

        // ── P1: Fire + stopped at ground → open door immediately ─────────────
        end else if (smoke_at_ground && !door_open) begin
            door_open  <= 1'b1;
            door_timer <= 27'd0;

        // ── P2: Sustained motion (2+ cycles) → hold door closed ──────────────
        end else if (moving && moving_prev) begin
            door_open  <= 1'b0;
            door_timer <= 27'd0;

        // ── P3: Fire, still descending (above floor 0) → door stays closed ───
        end else if (smoke_alert && current_floor != 2'd0) begin
            door_open  <= 1'b0;
            door_timer <= 27'd0;

        // ── P4: VIP already parked at target floor → open immediately ─────────
        end else if (vip_at_floor && !moving && !door_open) begin
            door_open  <= 1'b1;
            door_timer <= 27'd0;

        // ── P5: Normal arrival at a requested floor → open ────────────────────
        end else if (arrival) begin
            case (current_floor)
                2'd0: if (req_floor0) begin door_open <= 1'b1; door_timer <= 27'd0; end
                2'd1: if (req_floor1) begin door_open <= 1'b1; door_timer <= 27'd0; end
                2'd2: if (req_floor2) begin door_open <= 1'b1; door_timer <= 27'd0; end
                default: ;
            endcase

        // ── P6: Door is open → run 2-second auto-close timer ─────────────────
        end else if (door_open) begin
            if (door_timer >= DOOR_OPEN_TIME - 1) begin
                door_open  <= 1'b0;
                door_timer <= 27'd0;
            end else begin
                door_timer <= door_timer + 27'd1;
            end
        end
    end
endmodule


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
