#ifndef __I_CE__
#define __I_CE__

/* The view uses the first half of the 150 KB screen memory (320x240, 8 bits per pixel);
   Doom draws into a hidden 240x160 buffer in the second half. */
#define CE_LCD_PIXELS  ((uint8_t *)0xD40000)
#define CE_BACK_BUFFER ((uint8_t *)0xD52C00)
#define CE_SAVED_VIEW  ((uint8_t *)0xD64000) // up to the end of the screen memory at 0xD65800

#endif
