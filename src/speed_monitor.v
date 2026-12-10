`default_nettype none
// ============================================================
// Automotive Overspeed Warning System - Verilog HDL
// Window T = 3.6 * C / N  ->  pulse count per window = speed in km/h
// ============================================================

// 1. Synchronizer + glitch filter (3 equal samples) + rising-edge detector
module sync_filter_edge (
  input wire clk, rst_n, din,
  output wire pulse
);
  reg [1:0] sync;
  reg [2:0] hist;
  reg filt, filt_d;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin sync <= 2'b00; hist <= 3'b000; filt <= 1'b0; filt_d <= 1'b0; end
    else begin
      sync <= {sync[0], din};
      hist <= {hist[1:0], sync[1]};
      if (&hist)       filt <= 1'b1;
      else if (~|hist) filt <= 1'b0;
      filt_d <= filt;
    end
  assign pulse = filt & ~filt_d;
endmodule

// 2. Gate timer: one-cycle tick every GATE_CYCLES clocks
module gate_timer #(parameter GATE_CYCLES = 7_320_000) (
  input wire clk, rst_n,
  output reg tick
);
  localparam W = $clog2(GATE_CYCLES);
  reg [W-1:0] cnt;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin cnt <= 0; tick <= 1'b0; end
    else if (cnt == GATE_CYCLES-1) begin cnt <= 0; tick <= 1'b1; end
    else begin cnt <= cnt + 1'b1; tick <= 1'b0; end
endmodule

// 3. Speed counter: pulses per window = speed in km/h (saturates at 255)
module speed_counter (
  input wire clk, rst_n, pulse, tick,
  output reg [7:0] speed
);
  reg [7:0] cnt;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin cnt <= 8'd0; speed <= 8'd0; end
    else if (tick) begin
      speed <= cnt;
      cnt   <= pulse ? 8'd1 : 8'd0;
    end
    else if (pulse && cnt != 8'hFF) cnt <= cnt + 1'b1;
endmodule

// 4. Zone -> speed limit lookup
module limit_select (
  input wire [1:0] zone,
  output reg [7:0] limit
);
  always @(*)
    case (zone)
      2'd0:    limit = 8'd25;   // School
      2'd1:    limit = 8'd50;   // City
      2'd2:    limit = 8'd80;   // Highway
      default: limit = 8'd100;  // Expressway
    endcase
endmodule

// 5. Overspeed FSM (Moore) with persistence filter + hysteresis
module overspeed_fsm (
  input wire clk, rst_n, eval,
  input wire [7:0] speed, limit,
  output reg [1:0] state,
  output wire violation_evt
);
  localparam SAFE = 2'd0, CAUTION = 2'd1, OVER = 2'd2, CRIT = 2'd3;
  reg prev_over;
  wire [8:0] spd = {1'b0, speed};
  wire [8:0] lim = {1'b0, limit};
  wire over      = (spd >= lim);
  wire crit      = (spd >= lim + 9'd20);
  wire caution   = (spd + 9'd5 >= lim);
  wire exit_ok   = (spd + 9'd3 <  lim);
  wire alarm     = state[1];
  reg  [1:0] nxt;
  reg  viol;

  always @(*) begin
    viol = 1'b0;
    if (alarm)
      nxt = exit_ok ? (caution ? CAUTION : SAFE) : (crit ? CRIT : OVER);
    else if (over && prev_over) begin
      nxt  = crit ? CRIT : OVER;
      viol = 1'b1;
    end
    else
      nxt = caution ? CAUTION : SAFE;
  end

  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin state <= SAFE; prev_over <= 1'b0; end
    else if (eval) begin state <= nxt; prev_over <= over; end

  assign violation_evt = eval & viol;
endmodule

// 6. Alert generator: LEDs + buzzer (2 Hz beep OVER, 8 Hz beep CRIT)
module alert_gen #(parameter CLK_FREQ = 50_000_000) (
  input wire clk, rst_n,
  input wire [1:0] state,
  output wire led_green, led_yellow, led_red, buzzer
);
  localparam HALF = CLK_FREQ / 16;
  localparam W    = $clog2(HALF);
  reg [W-1:0] cnt;
  reg [2:0]   ph;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin cnt <= 0; ph <= 3'd0; end
    else if (cnt == HALF-1) begin cnt <= 0; ph <= ph + 1'b1; end
    else cnt <= cnt + 1'b1;
  assign led_green  = (state == 2'd0);
  assign led_yellow = (state == 2'd1);
  assign led_red    = state[1];
  assign buzzer     = (state == 2'd2) ? ph[2] :
                      (state == 2'd3) ? ph[0] :
                      1'b0;
endmodule

// 7. Violation counter (saturating)
module violation_counter (
  input wire clk, rst_n, evt,
  output reg [7:0] count
);
  always @(posedge clk or negedge rst_n)
    if (!rst_n) count <= 8'd0;
    else if (evt && count != 8'hFF) count <= count + 1'b1;
endmodule

// 8. Top level
module speed_monitor_top #(
  parameter CLK_FREQ       = 50_000_000,
  parameter WHEEL_CIRC_MM  = 1952,
  parameter PULSES_PER_REV = 48
) (
  input wire clk, rst_n, wheel_pulse,
  input wire [1:0] zone,
  output wire [7:0] speed,
  output wire [1:0] state,
  output wire led_green, led_yellow, led_red, buzzer,
  output wire [7:0] violations
);
  localparam [63:0] GATE_CYCLES =
    (64'd36 * CLK_FREQ * WHEEL_CIRC_MM + 64'd5000 * PULSES_PER_REV) /
    (64'd10000 * PULSES_PER_REV);

  wire pulse, tick, viol_evt;
  wire [7:0] limit;
  reg  tick_d;

  always @(posedge clk or negedge rst_n)
    if (!rst_n) tick_d <= 1'b0;
    else        tick_d <= tick;

  sync_filter_edge  u_sync  (.clk(clk), .rst_n(rst_n), .din(wheel_pulse), .pulse(pulse));
  gate_timer #(.GATE_CYCLES(GATE_CYCLES))
                    u_gate  (.clk(clk), .rst_n(rst_n), .tick(tick));
  speed_counter     u_cnt   (.clk(clk), .rst_n(rst_n), .pulse(pulse), .tick(tick), .speed(speed));
  limit_select      u_lim   (.zone(zone), .limit(limit));
  overspeed_fsm     u_fsm   (.clk(clk), .rst_n(rst_n), .eval(tick_d), .speed(speed),
                             .limit(limit), .state(state), .violation_evt(viol_evt));
  alert_gen #(.CLK_FREQ(CLK_FREQ))
                    u_alert (.clk(clk), .rst_n(rst_n), .state(state), .led_green(led_green),
                             .led_yellow(led_yellow), .led_red(led_red), .buzzer(buzzer));
  violation_counter u_viol  (.clk(clk), .rst_n(rst_n), .evt(viol_evt), .count(violations));
endmodule
