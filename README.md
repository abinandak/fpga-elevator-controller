# 3-Floor Elevator Controller (FPGA + ESP32 IoT)

A 3-floor elevator controller written in Verilog, with remote "VIP" floor calls from a phone through an ESP32 and Blynk.

## Features
- Floor requests from debounced push buttons
- Smoke/gas alarm input with LED and buzzer
- VIP floor call and cancel from the Blynk app
- Status (floor, door, motion, smoke) reported back to the app over UART
- Seven-segment display output

## Hardware
- Edge Artix-7 board (xc7a35tft256-1), 50 MHz clock
- ESP32 WROOM
- MG995 servo (lift, continuous rotation) and SG90 servo (door)
- MQ6 gas sensor (digital output, active low)

## Tools
Vivado 2025.2, Arduino IDE, Blynk

## UART protocol (9600 baud, 8N1)
| Direction | Bytes | Meaning |
|---|---|---|
| ESP32 to FPGA | `0` `1` `2` | VIP call to that floor |
| ESP32 to FPGA | `X` | Cancel VIP |
| FPGA to ESP32 | `0` `1` `2` | Current floor |
| FPGA to ESP32 | `D` / `d` | Door open / closed |
| FPGA to ESP32 | `M` / `m` | Moving / stopped |
| FPGA to ESP32 | `S` / `s` | Smoke detected / cleared |

## Running it
1. Add the Verilog and XDC files to a Vivado project, generate the bitstream and program the board.
2. Copy `secrets.example.h` to `secrets.h` in the sketch folder and fill in your details.
3. Upload the sketch to the ESP32.

## Team
Add team members' names here.
