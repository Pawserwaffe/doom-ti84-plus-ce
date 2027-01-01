# Doom8088 (https://github.com/FrenkelS/Doom8088, commit b3073a2) for the TI-84 Plus CE, as a flash app.
# make BENCH=1 builds the speed test in obj-bench and bin-bench instead.
NAME = DOOMCE
APPLICATION = YES
CFLAGS = -Oz -Isrc -Isrc/ce -Isrc/stub -fno-math-errno -Wno-incompatible-pointer-types \
	-D_M_I386 -DC_ONLY -DFLAT_SPAN -DVIEWWINDOWWIDTH=120

ifeq ($(BENCH),1)
CFLAGS += -DBENCH
OBJDIR = obj-bench
BINDIR = bin-bench
endif

include $(shell cedev-config --makefile)
