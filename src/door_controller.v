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
