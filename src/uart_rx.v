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
