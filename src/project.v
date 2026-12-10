/*
 * Tiny Tapeout wrapper - Zone-aware Overspeed Warning System
 * Author: Jhasmitha D
 */
`default_nettype none

module tt_um_jhasmithad_overspeed (
    input  wire [7:0] ui_in,    // ui[0] wheel pulse, ui[2:1] zone
    output wire [7:0] uo_out,   // LEDs, buzzer, state
    input  wire [7:0] uio_in,   // unused
    output wire [7:0] uio_out,  // speed in km/h
    output wire [7:0] uio_oe,   // all bidirectional pins are outputs
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
  wire [7:0] speed, violations;
  wire [1:0] state;
  wire g, y, r, buzz;

  speed_monitor_top #(.CLK_FREQ(50_000_000), .WHEEL_CIRC_MM(1952), .PULSES_PER_REV(48)) u_core (
    .clk(clk), .rst_n(rst_n),
    .wheel_pulse(ui_in[0]), .zone(ui_in[2:1]),
    .speed(speed), .state(state),
    .led_green(g), .led_yellow(y), .led_red(r), .buzzer(buzz),
    .violations(violations));

  assign uo_out  = {2'b00, state, buzz, r, y, g};
  assign uio_out = speed;
  assign uio_oe  = 8'hFF;

  wire _unused = &{ena, uio_in, ui_in[7:3], violations, 1'b0};
endmodule
