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
