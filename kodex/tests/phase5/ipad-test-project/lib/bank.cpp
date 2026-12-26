#include "../bank.h"
#include <cstdio>

Trace::~Trace() { std::printf("cleanup %s\n", name); }

int withdraw(int balance, int amount) {
    Trace t("withdraw");
    if (amount > balance) throw Insufficient(amount - balance);
    return balance - amount;
}
