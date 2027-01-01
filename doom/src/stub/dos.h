/* The DOS memory calls that use this are never reached on the calculator. */
#include <stdint.h>
union REGS { struct { uint8_t al, ah; } h; struct { uint16_t ax, bx, dx; } w; };
#define int386(vector, in, out) ((void)0)
