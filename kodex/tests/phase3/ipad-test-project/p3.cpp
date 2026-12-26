#include <cstdio>
#include "p3.h"

int main() {
    std::printf("player=%d world=%d render=%d square=%d c=%d\n",
                player(), world(), render(), square(4), c_add(2, 3));
    return 0;
}
