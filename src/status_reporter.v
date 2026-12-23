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
            if (!tx_busy && !tx_valid) begin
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
