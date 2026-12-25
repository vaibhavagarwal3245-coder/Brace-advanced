/* <termios.h> subset for Brace. Clearing ICANON asks the app to deliver every keystroke at once
   and to treat the output as an ANSI terminal; restoring it returns to line mode. */
#ifndef BRACE_TERMIOS_H
#define BRACE_TERMIOS_H
#include <errno.h>
#include <unistd.h>
#include "brace_host.h"
typedef unsigned int tcflag_t;
typedef unsigned char cc_t;
#define NCCS 32
struct termios { tcflag_t c_iflag, c_oflag, c_cflag, c_lflag; cc_t c_cc[NCCS]; };
#define ISIG 0000001
#define ICANON 0000002
#define ECHO 0000010
#define ECHONL 0000100
#define IEXTEN 0100000
#define ICRNL 0000400
#define IXON 0002000
#define OPOST 0000001
#define VTIME 5
#define VMIN 6
#define TCSANOW 0
#define TCSADRAIN 1
#define TCSAFLUSH 2
#define TCIFLUSH 0
__attribute__((weak)) struct termios brace_tio = { ICRNL | IXON, OPOST, 0, ISIG | ICANON | ECHO | IEXTEN, {0} };
static inline int tcgetattr(int fd, struct termios *t) {
    if (fd != 0 || !t) { errno = ENOTTY; return -1; }
    *t = brace_tio; return 0;
}
static inline int tcsetattr(int fd, int act, const struct termios *t) {
    (void)act;
    if (fd != 0 || !t) { errno = ENOTTY; return -1; }
    brace_tio = *t;
    brace_term_raw(!(t->c_lflag & ICANON));
    return 0;
}
static inline int tcflush(int fd, int q) { (void)fd; (void)q; return 0; }
static inline void cfmakeraw(struct termios *t) { t->c_lflag &= ~(ECHO | ECHONL | ICANON | ISIG | IEXTEN); t->c_iflag &= ~(ICRNL | IXON); t->c_oflag &= ~OPOST; }
#endif
