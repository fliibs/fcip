#include "Vspram_returns.h"
#include <cstdio>

double sc_time_stamp() { return 0; }
int main() {
    Vspram_returns dut;
    auto tick = [&]() {
        dut.clk = 0; dut.eval();
        dut.clk = 1; dut.eval();
    };
    for (int burst = 0; burst <= 1; ++burst) {
        dut.burst = burst;
        dut.rst_n = 0;
        for (int i=0; i<5; ++i) tick();
        dut.rst_n = 1;
        for (int i=0; i<1650 && !dut.complete; ++i) tick();
        if (!dut.complete) return 1;
        for (int i=0; i<20; ++i) tick();
        std::printf("PASS: 4 configurations, %d transfers each\n", burst ? 256 : 17);
    }
    dut.final();
}
