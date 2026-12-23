// Wi-Fi and Blynk credentials live in secrets.h (never upload that file).
// It MUST be included before the Blynk header.
#include "secrets.h"
#define BLYNK_PRINT Serial

#include <WiFi.h>
#include <BlynkSimpleEsp32.h>

#define FPGA_SERIAL  Serial2
#define FPGA_TX_PIN  17   // -> FPGA uart_rx_pin (T12)
#define FPGA_RX_PIN  16   // <- FPGA uart_tx_pin (P14)
#define FPGA_BAUD    9600

#define VP_LBL_FLOOR   V0
#define VP_LED_DOOR    V1
#define VP_LED_VIP     V2
#define VP_LED_MOVE    V8
#define VP_LED_SMOKE   V9
#define VP_LBL_STATUS  V10

#define LED_ON  255
#define LED_OFF 0

int  currentFloor  = 0;
bool doorIsOpen    = false;
bool elevMoving    = false;
bool smokeDetected = false;
bool vipActive     = false;
int  vipFloor      = -1;

BlynkTimer timer;

void sendToFPGA(char cmd, const String& msg) {
  FPGA_SERIAL.write(cmd);
  Blynk.virtualWrite(VP_LBL_STATUS, msg);
}

void syncVipState() {
  if (!vipActive) return;
  if (smokeDetected || (doorIsOpen && currentFloor == vipFloor)) {
    vipActive = false;
    vipFloor  = -1;
  }
}

void readFPGAFeedback() {
  while (FPGA_SERIAL.available()) {
    char c = FPGA_SERIAL.read();
    switch (c) {
      case '0': currentFloor  = 0;     break;
      case '1': currentFloor  = 1;     break;
      case '2': currentFloor  = 2;     break;
      case 'D': doorIsOpen    = true;  break;
      case 'd': doorIsOpen    = false; break;
      case 'M': elevMoving    = true;  break;
      case 'm': elevMoving    = false; break;
      case 'S': smokeDetected = true;  break;
      case 's': smokeDetected = false; break;
      default: break;
    }
  }
  syncVipState();
}

void updateBlynkDisplay() {
  Blynk.virtualWrite(VP_LBL_FLOOR, String(currentFloor));
  Blynk.virtualWrite(VP_LED_DOOR,  doorIsOpen    ? LED_ON : LED_OFF);
  Blynk.virtualWrite(VP_LED_VIP,   vipActive     ? LED_ON : LED_OFF);
  Blynk.virtualWrite(VP_LED_MOVE,  elevMoving    ? LED_ON : LED_OFF);
  Blynk.virtualWrite(VP_LED_SMOKE, smokeDetected ? LED_ON : LED_OFF);

  String st;
  if (smokeDetected)  st = "FIRE! Moving to floor 0";
  else if (vipActive) st = "VIP -> Floor " + String(vipFloor);
  else                st = "Floor: " + String(currentFloor);
  Blynk.virtualWrite(VP_LBL_STATUS, st);
}

void requestVip(int targetFloor) {
  if (targetFloor < 0 || targetFloor > 2) return;
  if (smokeDetected) {
    Blynk.virtualWrite(VP_LBL_STATUS, "Fire mode - VIP disabled");
    return;
  }
  vipActive = true;
  vipFloor  = targetFloor;
  sendToFPGA((char)('0' + targetFloor), "VIP -> Floor " + String(targetFloor));
}

BLYNK_WRITE(V4) { if (param.asInt() == 1) requestVip(0); }
BLYNK_WRITE(V5) { if (param.asInt() == 1) requestVip(1); }
BLYNK_WRITE(V6) { if (param.asInt() == 1) requestVip(2); }

BLYNK_WRITE(V7) {
  if (param.asInt() == 1) {
    vipActive = false;
    vipFloor  = -1;
    sendToFPGA('X', "VIP Cancelled");
  }
}

void setup() {
  Serial.begin(115200);
  FPGA_SERIAL.begin(FPGA_BAUD, SERIAL_8N1, FPGA_RX_PIN, FPGA_TX_PIN);

  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  Serial.print("Connecting to WiFi");
  unsigned long t0 = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - t0 < 20000) { delay(500); Serial.print("."); }
  if (WiFi.status() == WL_CONNECTED) { Serial.print("\nWiFi OK, IP: "); Serial.println(WiFi.localIP()); }
  else { Serial.print("\nWiFi FAILED, status = "); Serial.println(WiFi.status()); }
  Blynk.config(BLYNK_AUTH_TOKEN);
  Blynk.connect(10000);

  Blynk.virtualWrite(VP_LBL_FLOOR,  "0");
  Blynk.virtualWrite(VP_LED_DOOR,   LED_OFF);
  Blynk.virtualWrite(VP_LED_VIP,    LED_OFF);
  Blynk.virtualWrite(VP_LED_MOVE,   LED_OFF);
  Blynk.virtualWrite(VP_LED_SMOKE,  LED_OFF);
  Blynk.virtualWrite(VP_LBL_STATUS, "System Ready");

  timer.setInterval(500L, updateBlynkDisplay);
}

void loop() {
  Blynk.run();
  timer.run();
  readFPGAFeedback();
}
