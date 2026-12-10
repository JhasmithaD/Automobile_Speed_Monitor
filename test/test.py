# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles


@cocotb.test()
async def test_project(dut):
    dut._log.info("Start")

    clock = Clock(dut.clk, 20, unit="ns")   # 50 MHz
    cocotb.start_soon(clock.start())

    # Reset with no wheel pulses, City zone (zone = 1 -> ui_in[2:1] = 01)
    dut.ena.value = 1
    dut.ui_in.value = 0b010
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 20)

    uo = int(dut.uo_out.value)
    dut._log.info(f"uo_out = {uo:08b}, speed = {int(dut.uio_out.value)}")

    # Standing still: SAFE state -> green LED on, others off, buzzer off, speed 0
    assert uo & 0b1 == 1, "green LED should be on after reset"
    assert (uo >> 1) & 0b111 == 0, "yellow, red and buzzer should be off"
    assert (uo >> 4) & 0b11 == 0, "state should be SAFE (0)"
    assert int(dut.uio_out.value) == 0, "speed should read 0 km/h"
    assert int(dut.uio_oe.value) == 0xFF, "speed pins should be outputs"
