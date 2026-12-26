#include "bank.h"
#include <cstdio>
#include <string>
#include <vector>

int main() {
    try {
        Trace t("main");
        withdraw(50, 80);
    } catch (const Insufficient& e) {
        std::printf("%s, missing %d\n", e.what(), e.missing);
    }

    try {
        try { std::vector<int>().at(0); }
        catch (...) { std::puts("rethrowing"); throw; }
    } catch (const std::out_of_range&) {
        std::puts("out_of_range caught");
    }

    try { std::stoi("abc"); }
    catch (const std::invalid_argument&) { std::puts("invalid_argument caught"); }

    withdraw(1, 2);   // deliberately uncaught
}
