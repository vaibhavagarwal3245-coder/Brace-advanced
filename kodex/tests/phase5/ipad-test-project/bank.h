#pragma once
#include <stdexcept>
#include <string>

struct Trace {
    const char* name;
    explicit Trace(const char* n) : name(n) {}
    ~Trace();
};

struct Insufficient : std::runtime_error {
    int missing;
    explicit Insufficient(int m) : std::runtime_error("insufficient funds"), missing(m) {}
};

int withdraw(int balance, int amount);
