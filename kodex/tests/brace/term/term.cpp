// Brace's own POSIX terminal test (a stand-in; NOT the user's car1.cpp).
#include <iostream>
#include <csignal>
#include <termios.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/select.h>
static termios old;
static bool keyReady() { fd_set s; FD_ZERO(&s); FD_SET(STDIN_FILENO, &s); timeval tv{0, 0}; return select(1, &s, nullptr, nullptr, &tv) > 0; }
int main() {
    signal(SIGINT, SIG_DFL);
    if (tcgetattr(STDIN_FILENO, &old)) return 1;
    termios raw = old; raw.c_lflag &= ~(ICANON | ECHO); tcsetattr(STDIN_FILENO, TCSANOW, &raw);
    int x = 5, ticks = 0, idle = 0; bool run = true;
    std::cout << "\033[2J\033[?25l";
    while (run && ticks < 500) {
        if (keyReady()) { char c; if (read(STDIN_FILENO, &c, 1) == 1) { if (c == 'a') x--; if (c == 'd') x++; if (c == 'q') run = false; } }
        else idle++;
        std::cout << "\033[H\033[32mx=" << x << "\033[0m\033[K" << std::flush;
        usleep(20000); ticks++;
    }
    tcsetattr(STDIN_FILENO, TCSANOW, &old);
    std::cout << "\033[?25h\ndone x=" << x << " idle=" << (idle > 3) << " quit=" << !run << std::endl;
}
