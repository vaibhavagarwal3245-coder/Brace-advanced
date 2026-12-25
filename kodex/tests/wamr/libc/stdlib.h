/* Minimal stand-in for the WASI sysroot's <stdlib.h>, used only by the freestanding Linux test programs. */
#ifndef TEST_STDLIB_H
#define TEST_STDLIB_H
typedef unsigned long size_t;
void *malloc(size_t n);
void *realloc(void *p, size_t n);
void free(void *p);
#endif
